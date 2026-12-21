import XCTest
import UIKit
import SQLite3
import CryptoKit

/// Runs only on the owned two-app simulator lane. No result or document fixture
/// is written by this test: both apps execute their actual public UI and bridge.
final class MiniAppsAnnotationAcceptanceTests: FaithfulReaderUIBase {
    override var readerTestTier: TestTier { .realUI }

    // The isolated simulator provides test isolation. An actual URL callback
    // starts a new OS process without XCTest launch arguments.
    override var isolatesStudyWorkspace: Bool { false }


    private struct PickerPreferences: Decodable, Equatable {
        let favorites: [String]
        let hidden: Set<String>
        let opensInNewWindow: Bool
    }

    private struct PickerPreferencesEnvelope: Decodable {
        let schemaVersion: Int
        let value: PickerPreferences
    }

    private func pickerPreferences(in shared: URL) throws -> PickerPreferences {
        let path = shared.appendingPathComponent("preferences.json")
        guard FileManager.default.fileExists(atPath: path.path) else {
            return PickerPreferences(favorites: [], hidden: [], opensInNewWindow: true)
        }
        let envelope = try JSONDecoder().decode(PickerPreferencesEnvelope.self, from: Data(contentsOf: path))
        XCTAssertEqual(envelope.schemaVersion, 1)
        return envelope.value
    }

    @MainActor
    private func retainPickerSnapshot(named name: String, shared: URL) throws {
        retainScreenshot(app, named: name)
        let hierarchy = XCTAttachment(string: app.debugDescription)
        hierarchy.name = name + "-accessibility"
        hierarchy.lifetime = .keepAlways
        add(hierarchy)
        let path = shared.appendingPathComponent("preferences.json")
        if FileManager.default.fileExists(atPath: path.path) {
            let preferences = XCTAttachment(data: try Data(contentsOf: path), uniformTypeIdentifier: "public.json")
            preferences.name = name + "-actual-preferences"
            preferences.lifetime = .keepAlways
            add(preferences)
        }
    }

    private enum PickerLanguage {
        case english, hebrew

        var code: String { self == .hebrew ? "he" : "en" }
        var locale: String { self == .hebrew ? "he_IL" : "en_US" }
        var isRTL: Bool { self == .hebrew }
        var more: String { self == .hebrew ? "עוד" : "More" }
        var suggestions: String { self == .hebrew ? "הצעות" : "Suggestions" }
        var edit: String { self == .hebrew ? "עריכה" : "Edit" }
        var done: String { self == .hebrew ? "סיום" : "Done" }
        var addFavorite: String { self == .hebrew ? "הוספה למועדפים" : "Add to Favorites" }
        // UIKit.axbundle/he.lproj/Accessibility.strings and UIKitCore's
        // Localizable.strings in the installed iOS 27 runtime, not translated
        // guesses or positional substitutes for native editing controls.
        var reorder: String { self == .hebrew ? "שינוי הסדר" : "Reorder" }
        func deletionConfirmationLabels(for title: String) -> [String] {
            // UIKit's delete action label and both documented native AX
            // confirmation labels occur depending on the list presentation.
            switch self {
            case .hebrew: ["מחיקה", "אישור מחיקה", "אישור מחיקת " + title]
            case .english: ["Delete", "Confirm Deletion", "Confirm Deletion for " + title]
            }
        }
    }

    @MainActor
    private func verifyPickerEditing(shared: URL, language: PickerLanguage = .english) async throws {
        let original = try pickerPreferences(in: shared)
        let suffix = (isPad ? "ipad-" : "iphone-") + language.code
        func snapshot(_ stage: String) throws {
            try retainPickerSnapshot(named: "otzaria-picker-" + stage + "-" + suffix, shared: shared)
        }
        XCTAssertEqual(app.buttons["miniapps-more"].label, language.more)
        try snapshot("original-chooser")
        tap(app.buttons["miniapps-more"])
        let edit = app.buttons["miniapps-editor-edit"]
        let dismiss = app.buttons["miniapps-editor-dismiss"]
        XCTAssertTrue(edit.waitForExistence(timeout: 15) && dismiss.waitForExistence(timeout: 15))
        XCTAssertEqual(edit.label, language.edit)
        XCTAssertEqual(dismiss.label, language.done)
        XCTAssertTrue(edit.isHittable && dismiss.isHittable)
        if language.isRTL {
            XCTAssertLessThan(edit.frame.midX, dismiss.frame.midX,
                "The real Hebrew confirmation action must mirror to the left of dismissal")
        } else {
            XCTAssertGreaterThan(edit.frame.midX, dismiss.frame.midX)
        }
        let windowFrame = app.windows.firstMatch.frame
        let localeEvidence: [String: Any] = [
            "language": language.code, "locale": language.locale,
            "device": isPad ? "iPad" : "iPhone", "orientation": XCUIDevice.shared.orientation.rawValue,
            "launchArguments": app.launchArguments,
            "windowCount": app.windows.count,
            "windowFrame": ["x": windowFrame.minX, "y": windowFrame.minY,
                            "width": windowFrame.width, "height": windowFrame.height],
            "actualEditLabel": edit.label, "actualDismissLabel": dismiss.label,
            "actualEditMidX": edit.frame.midX, "actualDismissMidX": dismiss.frame.midX,
            "rtlToolbarGeometryObserved": edit.frame.midX < dismiss.frame.midX
        ]
        let localeAttachment = XCTAttachment(
            data: try JSONSerialization.data(withJSONObject: localeEvidence, options: [.sortedKeys]),
            uniformTypeIdentifier: "public.json")
        localeAttachment.name = "otzaria-picker-actual-locale-scene-" + suffix
        localeAttachment.lifetime = .keepAlways
        add(localeAttachment)
        try snapshot("more")
        let catalog = try XCTUnwrap(
            try JSONSerialization.jsonObject(with: Data(contentsOf: shared.appendingPathComponent("catalog.json")))
                as? [String: Any])
        let items = try XCTUnwrap(catalog["items"] as? [[String: Any]])
        let candidates = try items.compactMap { item -> (id: String, title: String)? in
            let id = try XCTUnwrap(item["id"] as? String)
            guard !original.favorites.contains(id), !original.hidden.contains(id),
                  app.buttons["miniapps-launch-" + id].exists else { return nil }
            let localized = item["localizedTitles"] as? [String: String] ?? [:]
            let title = try XCTUnwrap(localized[language.locale] ?? localized[language.code]
                ?? item["title"] as? String)
            return (id, title)
        }
        XCTAssertGreaterThanOrEqual(candidates.count, 2,
            "The real producer must expose two compatible suggestions through this native chooser")
        let first = try XCTUnwrap(candidates.first)
        let second = try XCTUnwrap(candidates.dropFirst().first)
        tap(edit)
        XCTAssertEqual(edit.label, language.done)
        XCTAssertFalse(dismiss.exists, "Edit mode has one native Done action")
        try snapshot("native-edit")

        let visibleRow = app.switches["miniapps-visible-" + first.id]
        XCTAssertTrue(visibleRow.waitForExistence(timeout: 15))
        let visible = visibleRow.switches.firstMatch
        XCTAssertTrue(visible.waitForExistence(timeout: 15) && visible.isHittable && visible.isEnabled)
        visible.tap()
        try await requireNativeCondition(timeout: 15) {
            try self.pickerPreferences(in: shared).hidden.contains(first.id) != original.hidden.contains(first.id)
        }
        XCTAssertTrue(visible.isHittable && visible.isEnabled)
        visible.tap()
        try await requireNativeCondition(timeout: 15) {
            try self.pickerPreferences(in: shared).hidden == original.hidden
        }
        for item in [first, second] {
            let addFavorite = app.buttons[language.addFavorite + ": " + item.title]
            XCTAssertTrue(addFavorite.waitForExistence(timeout: 15))
            tap(addFavorite)
            try await requireNativeCondition(timeout: 15) {
                try self.pickerPreferences(in: shared).favorites.contains(item.id)
            }
        }
        let firstCell = app.cells.containing(.staticText, identifier: first.title).firstMatch
        let secondCell = app.cells.containing(.staticText, identifier: second.title).firstMatch
        let reorderPredicate = NSPredicate(format: "label BEGINSWITH %@", language.reorder)
        let firstHandles = firstCell.buttons.matching(reorderPredicate)
        let secondHandles = secondCell.buttons.matching(reorderPredicate)
        XCTAssertTrue(firstHandles.firstMatch.waitForExistence(timeout: 15))
        XCTAssertTrue(secondHandles.firstMatch.waitForExistence(timeout: 15))
        XCTAssertEqual(firstHandles.count, 1)
        XCTAssertEqual(secondHandles.count, 1)
        let firstHandle = firstHandles.firstMatch
        let secondHandle = secondHandles.firstMatch
        XCTAssertTrue(firstHandle.isHittable && secondHandle.isHittable)
        if language.isRTL {
            XCTAssertLessThan(firstHandle.frame.midX, firstCell.frame.midX,
                "The Hebrew native list must place its trailing reorder handle on the left")
        } else {
            XCTAssertGreaterThan(firstHandle.frame.midX, firstCell.frame.midX)
        }
        try snapshot("favorites-before-native-drag")
        // Use the original MiniApps producer's native drag gesture. Moving
        // into the row center crosses the reorder boundary in both directions.
        let destination = firstCell.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15))
        secondHandle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 1.0, thenDragTo: destination)
        try await requireNativeCondition(timeout: 15) {
            let ordered = try self.pickerPreferences(in: shared).favorites
            guard let a = ordered.firstIndex(of: first.id), let b = ordered.firstIndex(of: second.id) else { return false }
            return b < a
        }
        try snapshot("favorites-after-native-drag")
        tap(edit)
        XCTAssertTrue(dismiss.waitForExistence(timeout: 15))
        tap(dismiss)
        XCTAssertTrue(app.buttons["miniapps-more"].waitForExistence(timeout: 15))
        tap(app.buttons["miniapps-more"])
        XCTAssertEqual(edit.label, language.edit)
        try snapshot("reopened-persisted-order")
        tap(edit)
        for item in [second, first] {
            let cell = app.cells.containing(.staticText, identifier: item.title).firstMatch
            // UIKit exposes its edit-mode accessory as a native image.
            // On iOS 27 the same accessory can appear twice in the AX tree.
            let removalAccessory = cell.images["minus.circle.fill"].firstMatch
            XCTAssertTrue(removalAccessory.waitForExistence(timeout: 15))
            try snapshot("native-removal-accessory-" + item.id)
            removalAccessory.tap()
            let removedImmediately = try await waitUntil(timeout: 1) {
                try !self.pickerPreferences(in: shared).favorites.contains(item.id)
            }
            if !removedImmediately {
                try snapshot("native-removal-confirmation-" + item.id)
                let expected = language.deletionConfirmationLabels(for: item.title)
                let matching = app.buttons.matching(NSPredicate(format: "label IN %@", expected))
                let confirm = matching.firstMatch
                XCTAssertTrue(confirm.waitForExistence(timeout: 5))
                XCTAssertEqual(matching.count, 1)
                XCTAssertTrue(confirm.isHittable)
                confirm.tap()
            }
            try await requireNativeCondition(timeout: 15) {
                try !self.pickerPreferences(in: shared).favorites.contains(item.id)
            }
        }
        func scrollToWindowSwitch() -> XCUIElement {
            // The SwiftUI row contains the actual UIKit switch. Bring the
            // destination into the viewport before requiring its child.
            let chooser = app.collectionViews.containing(.staticText, identifier: language.suggestions)
            XCTAssertTrue(chooser.firstMatch.waitForExistence(timeout: 15))
            XCTAssertEqual(chooser.count, 1, "Scroll only the original Apps list inside its popover or sheet")
            let list = chooser.firstMatch
            let window = app.switches["miniapps-new-window"].switches.firstMatch
            for _ in 0..<6 {
                if window.exists && window.isHittable { break }
                list.swipeUp()
            }
            XCTAssertTrue(window.waitForExistence(timeout: 15))
            XCTAssertTrue(window.isHittable && window.isEnabled)
            return window
        }
        let window = scrollToWindowSwitch()
        try snapshot("window-native-control-before-change")
        window.tap()
        try await requireNativeCondition(timeout: 15) {
            try self.pickerPreferences(in: shared).opensInNewWindow != original.opensInNewWindow
        }
        try snapshot("window-preference-changed")
        tap(edit)
        XCTAssertTrue(dismiss.waitForExistence(timeout: 15))
        tap(dismiss)
        let more = app.buttons["miniapps-more"]
        XCTAssertTrue(more.waitForExistence(timeout: 15))
        tap(more)
        tap(edit)
        let restoredWindow = scrollToWindowSwitch()
        let changedState = original.opensInNewWindow ? "0" : "1"
        XCTAssertEqual(restoredWindow.value as? String, changedState)
        XCTAssertNotEqual(try pickerPreferences(in: shared).opensInNewWindow, original.opensInNewWindow)
        restoredWindow.tap()
        try await requireNativeCondition(timeout: 15) {
            try self.pickerPreferences(in: shared) == original
        }
        try snapshot("window-preferences-restored")
        tap(edit)
        XCTAssertEqual(edit.label, language.edit)
        tap(dismiss)
        XCTAssertTrue(app.buttons["miniapps-more"].waitForExistence(timeout: 15))
    }

    private struct Content: Decodable {
        let text: String?
        let kind: String?
        let attachmentID: UUID?
        let name: String?
        let typeIdentifier: String?
    }
    private struct Selection: Decodable { let location: Int; let length: Int; let text: String }
    private struct Source: Decodable {
        let appID: String
        let documentID: String?
        let documentText: String?
        let kind: String?
        let selection: Selection?
        let metadata: [String: String]
    }
    private struct Callbacks: Decodable { let success: URL? }
    private struct Request: Decodable {
        let id: UUID
        let callbacks: Callbacks
        let appID: String
        let operation: String
        let source: Source
        let inputs: [Content]
    }
    private struct Result: Decodable {
        let requestID: UUID
        let status: String
        let operation: String
        let items: [Content]
        let metadata: [String: String]?
    }
    private struct Record: Decodable {
        let request: Request
        let result: Result?
        let acknowledged: Bool
    }
    private struct Document: Decodable {
        let profile: String
        let annotationID: Int64?
        let annotationUUID: String
        let draftNote: String
        let bookID: Int
        let contentID: Int
        let rangeLocation: Int
        let rangeLength: Int
        let context: String
        let isReaderSelection: Bool
    }
    private struct Receipt {
        let annotationID: Int64
        let annotationUUID: String
        let note: String
        let resultJSON: String
        let count: Int64
        let bookID: Int
        let contentID: Int
        let rangeLocation: Int
        let rangeLength: Int
        let context: String
    }

    /// Run this selector with the same qualified app/test bundle on iPhone
    /// Hebrew, then iPad Hebrew. It exercises real chooser preferences without
    /// repeating the five independent callback/document acceptance journeys.
    @MainActor
    func testSharedPickerHebrewRTLUsesNativeEditingAndPersistsPreferences() async throws {
        XCTAssertEqual(ProcessInfo.processInfo.environment["MINIAPPS_NATIVE_PRODUCER_BUNDLE"],
                       "com.itorah.hanlinminiapps")
        let shared = URL(fileURLWithPath: try XCTUnwrap(
            ProcessInfo.processInfo.environment["MINIAPPS_NATIVE_SHARED_GROUP"]
        )).appendingPathComponent("MiniAppsBridge/v1", isDirectory: true)
        if let requiredDevice = ProcessInfo.processInfo.environment["MINIAPPS_PICKER_EXPECTED_DEVICE"] {
            XCTAssertEqual(requiredDevice, isPad ? "ipad" : "iphone")
        }
        let producer = XCUIApplication(bundleIdentifier: "com.itorah.hanlinminiapps")
        producer.launchArguments = ["-AppleLanguages", "(he)", "-AppleLocale", "he_IL"]
        producer.launch()
        retainImageOriginProcess(producer, bundle: "com.itorah.hanlinminiapps", phase: "producer-launch")
        XCTAssertTrue(producer.wait(for: .runningForeground, timeout: 30))
        let ready = try await waitUntil(timeout: 30) {
            guard let data = try? Data(contentsOf: shared.appendingPathComponent("catalog.json")),
                  let value = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let items = value["items"] as? [[String: Any]] else { return false }
            return items.count >= 2 && items.contains { $0["id"] as? String == "nativeapp.textstudio" }
        }
        XCTAssertTrue(ready, "Use the installed original producer's actual catalog")
        let before = Set(try records(in: shared).map { $0.request.id })
        XCUIDevice.shared.orientation = isPad ? .landscapeLeft : .portrait
        launchReader(scenario: "readerDetail", backend: "otzaria", language: "he", recordViewport: true)
        XCTAssertFalse(app.launchArguments.contains("-smokeBypassBootstrap"))
        assertReaderHasText()
        tap(try originalStudyToolsActionInWindow())
        let tools = app.descendants(matching: .any)["torah-inspector-tools"]
        XCTAssertTrue(tools.waitForExistence(timeout: 15))
        let notes = tools.buttons.matching(NSPredicate(format: "label == %@", "הערות"))
        XCTAssertEqual(notes.count, 1, "Use the source-owned Hebrew Notes action")
        tap(notes.firstMatch)
        tap(app.buttons["torah-inspector-add-note"])
        let note = app.textViews["annotation-note-text"]
        XCTAssertTrue(note.waitForExistence(timeout: 15))
        XCTAssertEqual(note.value as? String ?? "", "")
        revealAddOns(); tap(app.buttons["otzaria-note-miniapps"])
        try await verifyPickerEditing(shared: shared, language: .hebrew)
        tap(app.buttons["miniapps-picker-dismiss"])
        XCTAssertTrue(note.waitForExistence(timeout: 15))
        tap(app.buttons["annotation-cancel-toolbar"])
        try await requireNativeCondition(timeout: 15) { !note.exists }
        XCTAssertEqual(Set(try records(in: shared).map { $0.request.id }), before,
            "Editing and dismissing the chooser must not enqueue a MiniApp invocation")
    }

    @MainActor
    func testOriginalNoteReturnsTextFromActualMiniAppsAndPersistsAfterRelaunch() async throws {
        executionTimeAllowance = 900
        XCTAssertTrue(isPad)
        XCTAssertEqual(ProcessInfo.processInfo.environment["MINIAPPS_NATIVE_PRODUCER_BUNDLE"],
                       "com.itorah.hanlinminiapps")
        let shared = URL(fileURLWithPath: try XCTUnwrap(
            ProcessInfo.processInfo.environment["MINIAPPS_NATIVE_SHARED_GROUP"]
        )).appendingPathComponent("MiniAppsBridge/v1", isDirectory: true)
        let producer = XCUIApplication(bundleIdentifier: "com.itorah.hanlinminiapps")
        producer.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        producer.launch()
        retainImageOriginProcess(producer, bundle: "com.itorah.hanlinminiapps", phase: "producer-launch")
        XCTAssertTrue(producer.wait(for: .runningForeground, timeout: 30))
        let catalog = shared.appendingPathComponent("catalog.json")
        let catalogReady = try await waitUntil(timeout: 30) {
            guard let data = try? Data(contentsOf: catalog),
                  let value = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let items = value["items"] as? [[String: Any]] else { return false }
            return items.contains { $0["id"] as? String == "nativeapp.textstudio" }
        }
        XCTAssertTrue(catalogReady,
                       "The actual producer must publish its TextStudio catalog")

        XCUIDevice.shared.orientation = .landscapeLeft
        launchReader(scenario: "readerDetail", backend: "otzaria", language: "en", recordViewport: true)
        XCTAssertFalse(app.launchArguments.contains("-smokeBypassBootstrap"))
        assertReaderHasText()
        if let originalDB = ProcessInfo.processInfo.environment["MINIAPPS_NATIVE_RICH_ONLY_ORIGINAL_DB"] {
            try await verifyOriginalRichEditorRoundTrips(producer: producer, shared: shared, databasePath: originalDB)
            return
        }
        try await openAnnotations()
        let priorRows = Set(annotationRows().allElementsBoundByIndex.map(\.identifier))
        tap(app.navigationBars["Annotations"].buttons["Close"])

        tap(try originalStudyToolsActionInWindow())
        let tools = app.segmentedControls["torah-inspector-tools"]
        XCTAssertTrue(tools.waitForExistence(timeout: 15))
        tap(tools.buttons["Notes"])
        tap(app.buttons["torah-inspector-add-note"])
        let note = app.textViews["annotation-note-text"]
        XCTAssertTrue(note.waitForExistence(timeout: 15))
        XCTAssertEqual(note.value as? String ?? "", "")
        tap(app.buttons["annotation-save-toolbar"])
        let closed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: note)
        let closedOutcome = await XCTWaiter.fulfillment(of: [closed], timeout: 30)
        XCTAssertEqual(closedOutcome, .completed)
        tap(app.buttons["torah-inspector-close"])
        try await openAnnotations()
        let currentRows = annotationRows()
        let additions = try await waitUntil(timeout: 15) {
            currentRows.allElementsBoundByIndex.filter { !priorRows.contains($0.identifier) }.count == 1
        }
        XCTAssertTrue(additions)
        let row = try XCTUnwrap(annotationRows().allElementsBoundByIndex.first { !priorRows.contains($0.identifier) })
        let rowIdentifier = row.identifier
        let rowID = try XCTUnwrap(Int64(rowIdentifier.dropFirst("original-book-annotation-".count)))
        editAnnotation(row)
        XCTAssertTrue(note.waitForExistence(timeout: 15))
        XCTAssertEqual(note.value as? String ?? "", "")

        let existingRequests = Set(try records(in: shared).map { $0.request.id })
        revealAddOns(); tap(app.buttons["otzaria-note-miniapps"])
        if ProcessInfo.processInfo.environment["MINIAPPS_NATIVE_CALLBACK_ACCEPTANCE_ONLY"] != "1" {
            try await verifyPickerEditing(shared: shared)
        }
        let textStudio = app.buttons["miniapps-launch-nativeapp.textstudio"]
        if !textStudio.waitForExistence(timeout: 3) {
            tap(app.buttons["miniapps-more"])
        }
        XCTAssertTrue(textStudio.waitForExistence(timeout: 15))
        tap(textStudio)
        XCTAssertTrue(producer.wait(for: .runningForeground, timeout: 30),
                      "The real URL must launch the separate producer app")
        let text = producer.textViews["miniapps.textstudio.editor"]
        XCTAssertTrue(text.waitForExistence(timeout: 30))
        XCTAssertEqual(text.value as? String ?? "", "", "Caret invocation starts an insertion, not a duplicate note")
        let pending = try XCTUnwrap(try records(in: shared).first { !existingRequests.contains($0.request.id) })
        XCTAssertEqual(pending.request.appID, "nativeapp.textstudio")
        XCTAssertEqual(pending.request.operation, "insert")
        XCTAssertEqual(pending.request.inputs.compactMap(\.text).joined(separator: "\n"), "")
        XCTAssertEqual(pending.request.source.appID, "com.davidpovarsky.chavrusatext")
        XCTAssertEqual(pending.request.source.documentText, "")
        XCTAssertFalse(pending.acknowledged)
        let documentData = Data(try XCTUnwrap(pending.request.source.metadata["otzaria.annotation.v1"]).utf8)
        let document = try JSONDecoder().decode(Document.self, from: documentData)
        XCTAssertEqual(document.annotationID, rowID)
        XCTAssertEqual(pending.request.source.documentID, document.annotationUUID)

        let returnedText = "MiniApps original note שלום " + UUID().uuidString
        XCTAssertTrue(text.isHittable)
        text.tap()
        text.typeText(returnedText)
        XCTAssertEqual(text.value as? String, returnedText)
        retainScreenshot(producer, named: "miniapps-real-textstudio-typed-result")
        let returnButton = producer.buttons["miniapps.textstudio.return"]
        XCTAssertTrue(returnButton.waitForExistence(timeout: 15) && returnButton.isHittable)
        returnButton.tap()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30),
                      "The producer must invoke the real source callback")
        let updated = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", returnedText), object: note)
        let updatedOutcome = await XCTWaiter.fulfillment(of: [updated], timeout: 30)
        XCTAssertEqual(updatedOutcome, .completed)
        let acknowledged = try await waitUntil(timeout: 15) {
            (try? self.records(in: shared).first { $0.request.id == pending.request.id }?.acknowledged) == true
        }
        XCTAssertTrue(acknowledged)
        let delivered = try XCTUnwrap(try records(in: shared).first { $0.request.id == pending.request.id })
        XCTAssertEqual(delivered.result?.requestID, pending.request.id)
        XCTAssertEqual(delivered.result?.status, "success")
        XCTAssertEqual(delivered.result?.operation, "insert")
        XCTAssertEqual(delivered.result?.items.compactMap(\.text).joined(separator: "\n"), returnedText)
        let receipt = try persistedReceipt(requestID: pending.request.id, databasePath: document.profile)
        XCTAssertEqual(receipt.annotationID, rowID)
        XCTAssertEqual(receipt.annotationUUID, document.annotationUUID)
        XCTAssertEqual(receipt.note, returnedText)
        XCTAssertEqual(receipt.count, 1)
        retainScreenshot(app, named: "otzaria-original-note-after-miniapps-callback")
        attachReceipt(receipt, requestID: pending.request.id, name: "miniapps-original-durable-ack")

        // The MiniApps result is already durably saved before the editor's Save.
        // Closing this sheet and recreating the source process must retain it.
        tap(app.buttons["annotation-cancel-toolbar"])
        XCTAssertTrue(app.navigationBars["Annotations"].waitForExistence(timeout: 15))
        tap(app.navigationBars["Annotations"].buttons["Close"])
        app.terminate()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 15))
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        assertReaderHasText()
        let restartReceipt = try persistedReceipt(requestID: pending.request.id, databasePath: document.profile)
        XCTAssertEqual(restartReceipt.annotationID, rowID)
        XCTAssertEqual(restartReceipt.annotationUUID, document.annotationUUID)
        XCTAssertEqual(restartReceipt.note, returnedText)
        XCTAssertEqual(restartReceipt.count, 1)
        attachReceipt(restartReceipt, requestID: pending.request.id, name: "miniapps-original-after-process-restart-sqlite")
        try await openAnnotations()
        XCTAssertEqual(Set(annotationRows().allElementsBoundByIndex.map(\.identifier)), priorRows.union([rowIdentifier]))
        let restored = app.buttons[rowIdentifier]
        XCTAssertTrue(restored.waitForExistence(timeout: 15))
        editAnnotation(restored)
        XCTAssertTrue(note.waitForExistence(timeout: 15))
        XCTAssertEqual(note.value as? String, returnedText,
                       "The same original row must reopen after a real source process restart")
        let after = try persistedReceipt(requestID: pending.request.id, databasePath: document.profile)
        XCTAssertEqual(after.annotationID, rowID)
        XCTAssertEqual(after.annotationUUID, document.annotationUUID)
        XCTAssertEqual(after.note, returnedText)
        XCTAssertEqual(after.count, 1, "Foreground recovery must not duplicate the persisted edit")
        retainScreenshot(app, named: "otzaria-original-note-after-process-relaunch")
        attachReceipt(after, requestID: pending.request.id, name: "miniapps-original-reopened-note")


        // A second actual invocation returns through Apple's URL delivery after
        // the source process is gone. No launch/activate/navigation assists it.
        let beforeCold = Set(try records(in: shared).map { $0.request.id })
        revealAddOns(); tap(app.buttons["otzaria-note-miniapps"])
        if !textStudio.waitForExistence(timeout: 3) { tap(app.buttons["miniapps-more"]) }
        XCTAssertTrue(textStudio.waitForExistence(timeout: 15))
        tap(textStudio)
        XCTAssertTrue(producer.wait(for: .runningForeground, timeout: 30))
        let coldEditors = producer.textViews.matching(identifier: "miniapps.textstudio.editor")
        XCTAssertTrue(coldEditors.firstMatch.waitForExistence(timeout: 30))
        XCTAssertEqual(coldEditors.count, 1, "Completed invocation must release its original editor")
        let coldEditor = coldEditors.element(boundBy: 0)
        XCTAssertEqual(coldEditor.value as? String ?? "", "")
        let coldPending = try XCTUnwrap(try records(in: shared).first { !beforeCold.contains($0.request.id) })
        XCTAssertEqual(coldPending.request.operation, "insert")
        XCTAssertEqual(coldPending.request.inputs.compactMap(\.text).joined(separator: "\n"), "")
        XCTAssertEqual(coldPending.request.source.documentText, returnedText)
        let coldDocument = try JSONDecoder().decode(Document.self, from:
            Data(try XCTUnwrap(coldPending.request.source.metadata["otzaria.annotation.v1"]).utf8))
        XCTAssertEqual(coldDocument.annotationID, rowID)
        XCTAssertEqual(coldDocument.annotationUUID, document.annotationUUID)
        XCTAssertEqual(coldDocument.profile, document.profile)
        XCTAssertEqual(coldDocument.draftNote, returnedText)
        let coldText = "MiniApps cold note שלום " + UUID().uuidString
        let original = returnedText as NSString
        let insertion = coldPending.request.source.selection.map { $0.location + $0.length } ?? original.length
        XCTAssertEqual(coldPending.request.source.selection?.length ?? 0, 0)
        XCTAssertGreaterThanOrEqual(insertion, 0)
        XCTAssertLessThanOrEqual(insertion, original.length)
        let expectedColdText = original.replacingCharacters(in: NSRange(location: insertion, length: 0), with: coldText)
        coldEditor.tap()
        coldEditor.typeText(coldText)
        XCTAssertEqual(coldEditor.value as? String, coldText)
        app.terminate()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 15), "Source must really terminate before Return")
        XCTAssertTrue(producer.wait(for: .runningForeground, timeout: 15))
        retainScreenshot(producer, named: "miniapps-cold-source-terminated-before-return")
        let coldReturn = producer.buttons["miniapps.textstudio.return"]
        XCTAssertTrue(coldReturn.waitForExistence(timeout: 15) && coldReturn.isHittable)
        coldReturn.tap()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 60),
                      "Only the actual producer callback may cold-launch the source")
        XCTAssertTrue(note.waitForExistence(timeout: 60),
                      "The original saved annotation editor must open without manual navigation")
        let coldUpdated = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == %@", expectedColdText), object: note)
        let coldUpdatedOutcome = await XCTWaiter.fulfillment(of: [coldUpdated], timeout: 30)
        XCTAssertEqual(coldUpdatedOutcome, .completed)
        let coldAcknowledged = try await waitUntil(timeout: 15) {
            (try? self.records(in: shared).first { $0.request.id == coldPending.request.id }?.acknowledged) == true
        }
        XCTAssertTrue(coldAcknowledged)
        let coldDelivered = try XCTUnwrap(try records(in: shared).first { $0.request.id == coldPending.request.id })
        XCTAssertEqual(coldDelivered.result?.requestID, coldPending.request.id)
        XCTAssertEqual(coldDelivered.result?.status, "success")
        XCTAssertEqual(coldDelivered.result?.operation, "insert")
        XCTAssertEqual(coldDelivered.result?.items.compactMap(\.text).joined(separator: "\n"), coldText)
        let coldReceipt = try persistedReceipt(requestID: coldPending.request.id, databasePath: document.profile)
        XCTAssertEqual(coldReceipt.annotationID, rowID)
        XCTAssertEqual(coldReceipt.annotationUUID, document.annotationUUID)
        XCTAssertEqual(coldReceipt.note, expectedColdText)
        XCTAssertEqual(coldReceipt.count, 1)
        let firstReceiptAfterCold = try persistedReceipt(requestID: pending.request.id, databasePath: document.profile)
        XCTAssertEqual(firstReceiptAfterCold.annotationID, rowID)
        XCTAssertEqual(firstReceiptAfterCold.count, 1, "Cold recovery must not replay the already acknowledged insertion")
        XCTAssertEqual(firstReceiptAfterCold.resultJSON, receipt.resultJSON)
        retainScreenshot(app, named: "otzaria-original-note-restored-by-cold-callback")
        attachReceipt(coldReceipt, requestID: coldPending.request.id, name: "miniapps-original-cold-callback-note")
        try await verifyReaderSelectionRoundTrip(producer: producer, shared: shared, original: document,
            expectedRows: priorRows.union([rowIdentifier]))
        let editorAfterReader = try persistedReceipt(requestID: coldPending.request.id, databasePath: document.profile)
        XCTAssertEqual(editorAfterReader.note, expectedColdText, "Reader output must create its own linked note")
        try await verifyOriginalRichEditorRoundTrips(producer: producer, shared: shared, databasePath: document.profile)
        XCTAssertEqual(try persistedReceipt(requestID: coldPending.request.id,
            databasePath: document.profile).note, expectedColdText,
            "The separate rich note must not change the first original note")
    }


    /// One real two-app invocation. Only empty destination folders are prepared
    /// by XCTest; Settings and the security-scoped Files picker move the real
    /// database. No callback, result, receipt, or annotation fixture is injected.
    @MainActor
    func testPendingTextStudioResultResumesAfterOriginalAnnotationFolderReturns() async throws {
        executionTimeAllowance = 480
        XCTAssertTrue(isPad)
        XCTAssertEqual(ProcessInfo.processInfo.environment["MINIAPPS_NATIVE_PRODUCER_BUNDLE"],
                       "com.itorah.hanlinminiapps")
        let shared = URL(fileURLWithPath: try XCTUnwrap(
            ProcessInfo.processInfo.environment["MINIAPPS_NATIVE_SHARED_GROUP"]
        )).appendingPathComponent("MiniAppsBridge/v1", isDirectory: true)
        // The owning runner supplies simctl's exact source data container.
        // Its original metadata must identify this app before creating folders.
        let container = URL(fileURLWithPath: try XCTUnwrap(
            ProcessInfo.processInfo.environment["MINIAPPS_RECOVERY_SOURCE_CONTAINER"]))
            .standardizedFileURL.resolvingSymlinksInPath()
        let metadata = try XCTUnwrap(try PropertyListSerialization.propertyList(
            from: Data(contentsOf: container.appendingPathComponent(".com.apple.mobile_container_manager.metadata.plist")),
            options: [], format: nil) as? [String: Any])
        XCTAssertEqual(metadata["MCMMetadataIdentifier"] as? String, "com.davidpovarsky.chavrusatext")
        guard metadata["MCMMetadataIdentifier"] as? String == "com.davidpovarsky.chavrusatext" else {
            throw error("The recovery fixture requires the actual source app's data container")
        }
        let documents = container.appendingPathComponent("Documents", isDirectory: true)
        let token = "MiniApps-Recovery-" + UUID().uuidString
        let originalFolder = documents.appendingPathComponent(token + "-A", isDirectory: true)
        let otherFolder = documents.appendingPathComponent(token + "-B", isDirectory: true)
        for folder in [originalFolder, otherFolder] {
            XCTAssertFalse(FileManager.default.fileExists(atPath: folder.path))
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
            XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: folder.path).isEmpty)
        }
        let originalDatabase = originalFolder.appendingPathComponent("Annotations.sqlite").path
        let otherDatabase = otherFolder.appendingPathComponent("Annotations.sqlite").path

        let producer = XCUIApplication(bundleIdentifier: "com.itorah.hanlinminiapps")
        producer.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        producer.launch()
        XCTAssertTrue(producer.wait(for: .runningForeground, timeout: 30))
        try await requireNativeCondition(timeout: 30) {
            guard let data = try? Data(contentsOf: shared.appendingPathComponent("catalog.json")),
                  let value = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let items = value["items"] as? [[String: Any]] else { return false }
            return items.contains { $0["id"] as? String == "nativeapp.textstudio" }
        }

        XCUIDevice.shared.orientation = .landscapeLeft
        launchReader(scenario: "readerDetail", backend: "otzaria", language: "en", recordViewport: true)
        XCTAssertFalse(app.launchArguments.contains("-smokeBypassBootstrap"))
        assertReaderHasText()
        let sourcePID = try recoverySourceProcessID()
        let sourceDisplayName = try XCTUnwrap(app.label.isEmpty ? nil : app.label)
        try await recoveryChooseAnnotationFolder(originalFolder, sourceDisplayName: sourceDisplayName)
        XCTAssertEqual(try recoverySourceProcessID(), sourcePID)
        assertReaderHasText()

        try await openAnnotations()
        let priorRows = Set(annotationRows().allElementsBoundByIndex.map(\.identifier))
        tap(app.navigationBars["Annotations"].buttons["Close"])
        tap(try originalStudyToolsActionInWindow())
        let tools = app.segmentedControls["torah-inspector-tools"]
        XCTAssertTrue(tools.waitForExistence(timeout: 15))
        tap(tools.buttons["Notes"])
        tap(app.buttons["torah-inspector-add-note"])
        let note = app.textViews["annotation-note-text"]
        XCTAssertTrue(note.waitForExistence(timeout: 15))
        let originalText = "Original recovery note שלום " + UUID().uuidString
        tap(note); note.typeText(originalText)
        tap(app.buttons["annotation-save-toolbar"])
        try await requireNativeCondition(timeout: 30) { !note.exists }
        tap(app.buttons["torah-inspector-close"])
        try await openAnnotations()
        try await requireNativeCondition(timeout: 15) {
            self.annotationRows().allElementsBoundByIndex.filter { !priorRows.contains($0.identifier) }.count == 1
        }
        let row = try XCTUnwrap(annotationRows().allElementsBoundByIndex.first { !priorRows.contains($0.identifier) })
        let rowID = try XCTUnwrap(Int64(row.identifier.dropFirst("original-book-annotation-".count)))
        editAnnotation(row)
        XCTAssertTrue(note.waitForExistence(timeout: 15))
        XCTAssertEqual(note.value as? String, originalText)

        let before = Set(try records(in: shared).map { $0.request.id })
        revealAddOns(); tap(app.buttons["otzaria-note-miniapps"])
        try await openActualTextStudio(producer)
        let pending = try XCTUnwrap(try records(in: shared).first { !before.contains($0.request.id) })
        XCTAssertEqual(pending.request.appID, "nativeapp.textstudio")
        XCTAssertEqual(pending.request.operation, "insert")
        XCTAssertEqual(pending.request.source.documentText, originalText)
        XCTAssertNil(pending.result)
        XCTAssertFalse(pending.acknowledged)
        let document = try JSONDecoder().decode(Document.self,
            from: Data(try XCTUnwrap(pending.request.source.metadata["otzaria.annotation.v1"]).utf8))
        XCTAssertEqual(document.profile, originalDatabase)
        XCTAssertEqual(document.annotationID, rowID)
        XCTAssertEqual(pending.request.source.documentID, document.annotationUUID)
        let baseline = try savedMiniAppsLaunchState(rowID: rowID, databasePath: originalDatabase)
        XCTAssertEqual(try recoveryReceiptCount(requestID: pending.request.id, databasePath: originalDatabase), 0)
        let returnedText = "Recovered MiniApps שלום " + UUID().uuidString
        let insertion = pending.request.source.selection?.location ?? (originalText as NSString).length
        XCTAssertEqual(pending.request.source.selection?.length ?? 0, 0)
        guard insertion >= 0, insertion <= (originalText as NSString).length else {
            throw error("The original request must retain its actual insertion point")
        }
        let expected = (originalText as NSString).replacingCharacters(
            in: NSRange(location: insertion, length: 0), with: returnedText)
        try typeActualStudioResult(returnedText, producer: producer)

        // Keep the actual producer draft open while the user selects another
        // annotation folder. The original migration moves the saved note to B.
        app.activate()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        XCTAssertEqual(try recoverySourceProcessID(), sourcePID)
        XCTAssertTrue(note.waitForExistence(timeout: 15))
        tap(app.buttons["annotation-cancel-toolbar"])
        XCTAssertTrue(app.navigationBars["Annotations"].waitForExistence(timeout: 15))
        tap(app.navigationBars["Annotations"].buttons["Close"])
        try await recoveryChooseAnnotationFolder(otherFolder, sourceDisplayName: sourceDisplayName)
        XCTAssertFalse(FileManager.default.fileExists(atPath: originalDatabase))
        XCTAssertEqual(try savedMiniAppsLaunchState(rowID: rowID, databasePath: otherDatabase), baseline)
        producer.activate()
        XCTAssertTrue(producer.wait(for: .runningForeground, timeout: 30))
        XCTAssertEqual(producer.textViews["miniapps.textstudio.editor"].value as? String, returnedText)
        try await returnActualStudioResult(producer)
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 60))
        XCTAssertEqual(try recoverySourceProcessID(), sourcePID)
        let wrongLibrary = app.alerts["Mini Apps"]
        XCTAssertTrue(wrongLibrary.waitForExistence(timeout: 30))
        XCTAssertTrue(wrongLibrary.staticTexts["Open the original library to receive this Mini App result."].exists)
        let delivered = try XCTUnwrap(try records(in: shared).first { $0.request.id == pending.request.id })
        XCTAssertEqual(delivered.result?.status, "success")
        XCTAssertEqual(delivered.result?.items.compactMap(\.text).joined(separator: "\n"), returnedText)
        XCTAssertFalse(delivered.acknowledged)
        XCTAssertEqual(try savedMiniAppsLaunchState(rowID: rowID, databasePath: otherDatabase), baseline)
        XCTAssertEqual(try recoveryReceiptCount(requestID: pending.request.id, databasePath: otherDatabase), 0)
        retainScreenshot(app, named: "miniapps-recovery-wrong-library-kept-real-result")
        tap(wrongLibrary.buttons["OK"])
        try await requireNativeCondition(timeout: 15) { !wrongLibrary.exists }

        // No new callback URL or process restart clears the suppression state.
        try await recoveryForeground(expectedPID: sourcePID)
        XCTAssertFalse(wrongLibrary.waitForExistence(timeout: 2),
                       "Unchanged wrong-library context must not repeat the error")
        XCTAssertFalse(try XCTUnwrap(try records(in: shared).first { $0.request.id == pending.request.id }).acknowledged)
        XCTAssertEqual(try savedMiniAppsLaunchState(rowID: rowID, databasePath: otherDatabase), baseline)
        let foreignReceiptCount = try recoveryReceiptCount(requestID: pending.request.id, databasePath: otherDatabase)
        XCTAssertEqual(foreignReceiptCount, 0)
        let negativeEvidence: [String: Any] = [
            "requestID": pending.request.id.uuidString, "sourcePID": sourcePID,
            "originalDatabase": originalDatabase, "foreignDatabase": otherDatabase,
            "foreignReceiptCount": foreignReceiptCount,
            "foreignAnnotationUnchanged": try savedMiniAppsLaunchState(rowID: rowID, databasePath: otherDatabase) == baseline,
            "acknowledged": try XCTUnwrap(try records(in: shared).first { $0.request.id == pending.request.id }).acknowledged
        ]
        let negative = XCTAttachment(data: try JSONSerialization.data(withJSONObject: negativeEvidence, options: [.sortedKeys]),
                                     uniformTypeIdentifier: "public.json")
        negative.name = "miniapps-recovery-actual-wrong-library-sqlite"
        negative.lifetime = .keepAlways; add(negative)

        try await recoveryChooseAnnotationFolder(originalFolder, sourceDisplayName: sourceDisplayName)
        XCTAssertFalse(FileManager.default.fileExists(atPath: otherDatabase),
                       "The original Settings migration moves the same database back to A")
        try await recoveryForeground(expectedPID: sourcePID)
        try await requireNativeCondition(timeout: 60) {
            (try? self.records(in: shared).first { $0.request.id == pending.request.id }?.acknowledged) == true
        }
        XCTAssertTrue(note.waitForExistence(timeout: 30))
        XCTAssertEqual(note.value as? String, expected)
        let receipt = try persistedReceipt(requestID: pending.request.id, databasePath: originalDatabase)
        XCTAssertEqual(receipt.annotationID, rowID)
        XCTAssertEqual(receipt.annotationUUID, document.annotationUUID)
        XCTAssertEqual(receipt.note, expected)
        XCTAssertEqual(receipt.count, 1)
        attachReceipt(receipt, requestID: pending.request.id, name: "miniapps-recovery-original-library-durable-commit")
        retainScreenshot(app, named: "miniapps-recovery-original-library-same-process")

        let saved = try savedMiniAppsLaunchState(rowID: rowID, databasePath: originalDatabase)
        try await recoveryForeground(expectedPID: sourcePID)
        XCTAssertFalse(wrongLibrary.waitForExistence(timeout: 2))
        let repeated = try persistedReceipt(requestID: pending.request.id, databasePath: originalDatabase)
        XCTAssertEqual(repeated.count, 1)
        XCTAssertEqual(repeated.resultJSON, receipt.resultJSON)
        XCTAssertEqual(repeated.note, expected)
        XCTAssertEqual(try savedMiniAppsLaunchState(rowID: rowID, databasePath: originalDatabase), saved,
                       "Repeated foreground must not append or mutate an already committed result")
        XCTAssertEqual(Set(try records(in: shared).map { $0.request.id }), before.union([pending.request.id]))
        attachReceipt(repeated, requestID: pending.request.id, name: "miniapps-recovery-repeated-foreground-one-receipt")
        retainScreenshot(app, named: "miniapps-recovery-repeated-foreground-unchanged")
    }

    @MainActor
    private func recoverySourceProcessID() throws -> Int {
        let description = app.debugDescription
        let range = try XCTUnwrap(description.range(of: #"pid:\s*[0-9]+"#, options: .regularExpression))
        return try XCTUnwrap(Int(description[range].dropFirst(4).trimmingCharacters(in: .whitespaces)))
    }

    @MainActor
    private func recoveryForeground(expectedPID: Int) async throws {
        XCUIDevice.shared.press(.home)
        try await requireNativeCondition(timeout: 15) {
            self.app.state == .runningBackground || self.app.state == .runningBackgroundSuspended
        }
        app.activate()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        XCTAssertEqual(try recoverySourceProcessID(), expectedPID,
                       "Recovery must use the original living coordinator, never a new process")
    }

    @MainActor
    private func recoveryChooseAnnotationFolder(_ folder: URL, sourceDisplayName: String) async throws {
        // The original Search tab exposes the shared Settings toolbar; the
        // Library tab restores the existing reader without a launch scenario.
        tap(findTabButton(hebrew: "חיפוש", english: "Search"))
        let settings = app.buttons["main-settings-button"]
        XCTAssertTrue(settings.waitForExistence(timeout: 15) && settings.isHittable)
        tap(settings)
        let choose = app.buttons["Choose Annotations Folder…"]
        for _ in 0..<6 {
            if choose.exists && choose.isHittable { break }
            let forms = app.collectionViews.allElementsBoundByIndex.filter(\.isHittable)
            let lists = forms.isEmpty ? app.tables.allElementsBoundByIndex.filter(\.isHittable) : forms
            XCTAssertEqual(lists.count, 1, "Scroll only the visible original Settings form")
            try XCTUnwrap(lists.count == 1 ? lists.first : nil).swipeUp()
        }
        XCTAssertTrue(choose.exists && choose.isHittable && choose.isEnabled)
        tap(choose)
        let chooseFolder = app.alerts.buttons["Choose Folder"]
        XCTAssertTrue(chooseFolder.waitForExistence(timeout: 15) && chooseFolder.isHittable)
        tap(chooseFolder)

        // Reuse the native Files-provider route exercised by the original
        // annotation export acceptance; only the folder target differs.
        let browse = app.buttons["Browse"]
        if browse.waitForExistence(timeout: 3), browse.isHittable { tap(browse) }
        let onDevice = app.buttons["On My iPad"]
        let onDeviceText = app.staticTexts["On My iPad"]
        if onDevice.waitForExistence(timeout: 5), onDevice.isHittable { tap(onDevice) }
        else {
            XCTAssertTrue(onDeviceText.exists && onDeviceText.isHittable)
            tap(onDeviceText)
        }
        for name in [sourceDisplayName, folder.lastPathComponent] {
            let predicate = NSPredicate(format: "label == %@ OR label BEGINSWITH %@", name, name + ",")
            try await requireNativeCondition(timeout: 15) {
                self.app.cells.matching(predicate).allElementsBoundByIndex.contains(where: \.isHittable)
                    || self.app.buttons.matching(predicate).allElementsBoundByIndex.contains(where: \.isHittable)
            }
            let cells = app.cells.matching(predicate).allElementsBoundByIndex.filter(\.isHittable)
            let folders = cells.isEmpty ? app.buttons.matching(predicate).allElementsBoundByIndex.filter(\.isHittable) : cells
            XCTAssertEqual(folders.count, 1, "Require the exact original Files-provider folder \(name)")
            tap(try XCTUnwrap(folders.count == 1 ? folders.first : nil))
        }
        let open = app.buttons["Open"]
        XCTAssertTrue(open.waitForExistence(timeout: 15) && open.isHittable && open.isEnabled)
        tap(open)
        try await requireNativeCondition(timeout: 30) {
            self.app.staticTexts[folder.path].exists
                && FileManager.default.fileExists(atPath: folder.appendingPathComponent("Annotations.sqlite").path)
        }
        retainScreenshot(app, named: "miniapps-recovery-selected-" + folder.lastPathComponent)
        tap(app.buttons["settings-done-button"])
        tap(findTabButton(hebrew: "ספר", english: "Library"))
    }

    private func recoveryReceiptCount(requestID: UUID, databasePath: String) throws -> Int64 {
        var handle: OpaquePointer?
        guard sqlite3_open_v2(databasePath, &handle, SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK,
              let database = handle else { throw error("Cannot inspect the actual recovery database") }
        defer { sqlite3_close(database) }
        XCTAssertEqual(sqlite3_db_readonly(database, "main"), 1)
        var schema: OpaquePointer?
        guard sqlite3_prepare_v2(database,
            "SELECT COUNT(*) FROM sqlite_master WHERE type='table' AND name='miniapps_result_receipts';",
            -1, &schema, nil) == SQLITE_OK, let schema else { throw error("Cannot inspect original receipt schema") }
        defer { sqlite3_finalize(schema) }
        guard sqlite3_step(schema) == SQLITE_ROW else { throw error("Cannot read original receipt schema") }
        let tables = sqlite3_column_int64(schema, 0)
        if tables == 0 { return 0 }
        XCTAssertEqual(tables, 1)
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, "SELECT COUNT(*) FROM miniapps_result_receipts WHERE request_id = ?;",
            -1, &statement, nil) == SQLITE_OK, let statement else { throw error("Cannot inspect original result receipts") }
        defer { sqlite3_finalize(statement) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        XCTAssertEqual(sqlite3_bind_text(statement, 1, requestID.uuidString, -1, transient), SQLITE_OK)
        guard sqlite3_step(statement) == SQLITE_ROW else { throw error("Cannot count original result receipts") }
        return sqlite3_column_int64(statement, 0)
    }

    private struct NativeContext: Decodable {
        struct Node: Decodable { let id: String; let bodyText: String? }
        let documentText: String
        let selectedText: String?
        let selectionLocation: Int?
        let selectionLength: Int?
        let blockIDs: [String]
        let nodes: [Node]
    }

    private struct RichState: Equatable {
        let revision: Int64
        let mutationID: UUID
        let payloadSHA256: String
        let bodySHA256: String
        let bodyBytes: Int
        let preview: String
    }

    @MainActor
    private func verifyOriginalRichEditorRoundTrips(producer: XCUIApplication, shared: URL, databasePath: String) async throws {
        for key in ["OTZARIA_ORIGINAL_EDITOR_QUALIFICATION", "OTZARIA_ORIGINAL_EDITOR_PROCESS_RESUME"] {
            XCTAssertNil(app.launchEnvironment[key], "Use the ordinary original editor")
        }
        try await openAnnotations()
        let previous = Set(annotationRows().allElementsBoundByIndex.map(\.identifier))
        tap(app.navigationBars["Annotations"].buttons["Close"])
        tap(try originalStudyToolsActionInWindow())
        let tools = app.segmentedControls["torah-inspector-tools"]
        XCTAssertTrue(tools.waitForExistence(timeout: 15))
        tap(tools.buttons["Notes"])
        tap(app.buttons["torah-inspector-add-note"])
        let quick = app.textViews["annotation-note-text"]
        XCTAssertTrue(quick.waitForExistence(timeout: 15))
        let first = "Original rich Alpha " + UUID().uuidString
        let second = "Original rich Beta שלום " + UUID().uuidString
        tap(quick); quick.typeText(first)
        tap(app.buttons["annotation-save-toolbar"])
        try await requireNativeCondition(timeout: 30) { !quick.exists }
        tap(app.buttons["torah-inspector-close"])
        try await openAnnotations()
        try await requireNativeCondition(timeout: 20) {
            self.annotationRows().allElementsBoundByIndex.filter { !previous.contains($0.identifier) }.count == 1
        }
        let row = try XCTUnwrap(annotationRows().allElementsBoundByIndex.first { !previous.contains($0.identifier) })
        let rowID = try XCTUnwrap(Int64(row.identifier.dropFirst("original-book-annotation-".count)))
        editAnnotation(row)
        let open = app.buttons["annotation-expanded-editor-open"]
        try await requireNativeCondition(timeout: 30) { open.exists && open.isEnabled }
        tap(open)
        var host = try await richHost()
        let firstBody = try await richBody(first, host: host)
        let keyboard = app.keyboards.firstMatch
        var activeDatabasePath = databasePath
        let seededThroughTextStudio = ProcessInfo.processInfo.environment["MINIAPPS_RICH_ORIGINAL_TEXTSTUDIO_SEED"] == "1"
        if seededThroughTextStudio {
            // Have the real MiniApp create the second original native block.
            // This checks the callback with the same product and persisted row.
            let known = Set(try records(in: shared).map { $0.request.id })
            tap(app.buttons["annotation-expanded-editor-miniapps"])
            try await confirmOriginalMiniAppsSave()
            try await openActualTextStudio(producer)
            let seed = try XCTUnwrap(try records(in: shared).first { !known.contains($0.request.id) })
            let document = try JSONDecoder().decode(Document.self, from:
                Data(try XCTUnwrap(seed.request.source.metadata["otzaria.annotation.v1"]).utf8))
            XCTAssertEqual(document.annotationID, rowID)
            XCTAssertEqual(seed.request.source.documentText, first)
            XCTAssertEqual(seed.request.operation, "insert")
            let baseline = try richState(rowID: rowID, databasePath: document.profile)
            try typeActualStudioResult(second, producer: producer)
            try await returnActualStudioResult(producer)
            XCTAssertTrue(app.wait(for: .runningForeground, timeout: 90))
            try await requireNativeCondition(timeout: 60) {
                (try? self.records(in: shared).first { $0.request.id == seed.request.id }?.acknowledged) == true
            }
            host = try await richHost()
            try await assertNativeBodies([first, second], host: host)
            let saved = try richState(rowID: rowID, databasePath: document.profile)
            XCTAssertEqual(saved.revision, baseline.revision + 1)
            XCTAssertEqual(saved.mutationID, seed.request.id)
            XCTAssertEqual(try persistedReceipt(requestID: seed.request.id, databasePath: document.profile).count, 1)
            attachRichState(saved, name: "miniapps-rich-second-native-block-via-textstudio")
            // The original launch receipt names the app's current container.
            activeDatabasePath = document.profile
        } else if ProcessInfo.processInfo.environment["MINIAPPS_RICH_ORIGINAL_PASTE_SEED"] == "1" {
            // Use the original clipboard command to create both real blocks.
            // This fixture leaves the keyboard-focus regression test available.
            UIPasteboard.general.string = first + "\n" + second
            firstBody.tap()
            firstBody.doubleTap()
            let selectAll = app.descendants(matching: .any)["Select All"].firstMatch
            XCTAssertTrue(selectAll.waitForExistence(timeout: 15) && selectAll.isHittable)
            selectAll.tap()
            let paste = app.descendants(matching: .any)["Paste"].firstMatch
            XCTAssertTrue(paste.waitForExistence(timeout: 15) && paste.isHittable)
            paste.tap()
            let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
            let allow = system.alerts.buttons["Allow Paste"].firstMatch
            if allow.exists && allow.isHittable { allow.tap() }
        } else {
            let firstBodyFrame = firstBody.frame
            firstBody.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)).tap()
            let returnKeys = keyboard.buttons.matching(NSPredicate(format: "label =[c] %@", "return"))
            try await requireNativeCondition(timeout: 20) {
                returnKeys.allElementsBoundByIndex.filter(\.isHittable).count == 1
            }
            let returnKey = try XCTUnwrap(returnKeys.allElementsBoundByIndex.first { $0.isHittable })
            returnKey.tap()
            // The user can type when the original editor has moved focus below
            // the original body. UIKit may expose placeholder text as the value.
            try await requireNativeCondition(timeout: 20) {
                host.textViews.allElementsBoundByIndex.filter {
                    $0.hasFocus && !$0.frame.isEmpty && $0.frame.midY > firstBodyFrame.midY
                }.count == 1
            }
            app.typeText(second)
        }
        let hide = keyboard.buttons.matching(NSPredicate(format: "label IN %@",
            ["Hide Keyboard", "Hide keyboard", "Dismiss Keyboard", "Dismiss keyboard"]))
        let visibleHide = hide.allElementsBoundByIndex.filter(\.isHittable)
        if visibleHide.count == 1 { visibleHide[0].tap() }
        try await assertNativeBodies([first, second], host: host)
        if !seededThroughTextStudio {
            // The keyboard fixture exercises a real caret. The TextStudio fixture
            // leaves the remounted editor unfocused so the native toolbar stays visible.
            tap(try await richBody(first, host: host))
        }
        let beforeWarm = Set(try records(in: shared).map { $0.request.id })
        let beforeChooser = try savedMiniAppsLaunchState(rowID: rowID, databasePath: activeDatabasePath)
        tap(app.buttons["annotation-expanded-editor-miniapps"])
        let cancelLaunch = app.descendants(matching: .any).matching(NSPredicate(format:
            "identifier == %@ OR label == %@", "annotation-miniapps-save-cancel", "Continue editing"))
        let confirmLaunch = app.buttons.matching(NSPredicate(format:
            "identifier == %@ OR label == %@", "annotation-miniapps-save-confirm", "Save and open Mini Apps"))
        try await requireNativeCondition(timeout: 15) {
            confirmLaunch.allElementsBoundByIndex.contains { $0.isHittable && $0.isEnabled }
        }
        XCTAssertEqual(try savedMiniAppsLaunchState(rowID: rowID, databasePath: activeDatabasePath), beforeChooser,
            "Opening the MiniApps confirmation must not save or publish a private native draft")
        XCTAssertEqual(Set(try records(in: shared).map { $0.request.id }), beforeWarm,
            "No outgoing MiniApps request exists before explicit confirmation")
        if let dismissButton = cancelLaunch.allElementsBoundByIndex.first(where: { $0.isHittable && $0.isEnabled }) {
            tap(dismissButton)
        } else {
            // The system iPad popover dismisses with an outside tap when it
            // omits the cancel-role button.
            let confirm = try XCTUnwrap(confirmLaunch.allElementsBoundByIndex.first { $0.isHittable && $0.isEnabled })
            let outside = host.coordinate(withNormalizedOffset: CGVector(dx: 0.16, dy: 0.48))
            XCTAssertFalse(confirm.frame.insetBy(dx: -24, dy: -96).contains(outside.screenPoint))
            outside.tap()
        }
        try await requireNativeCondition(timeout: 15) {
            !confirmLaunch.allElementsBoundByIndex.contains { $0.isHittable }
        }
        XCTAssertEqual(Set(try records(in: shared).map { $0.request.id }), beforeWarm)
        XCTAssertEqual(try savedMiniAppsLaunchState(rowID: rowID, databasePath: activeDatabasePath), beforeChooser,
            "Cancelling keeps the original saved note and all canonical versions unchanged")
        host = try await richHost()
        try await assertNativeBodies([first, second], host: host)
        retainScreenshot(app, named: "miniapps-cancel-kept-private-native-draft")
        tap(app.buttons["annotation-expanded-editor-miniapps"])
        try await confirmOriginalMiniAppsSave()
        try await openActualTextStudio(producer)
        let warm = try XCTUnwrap(try records(in: shared).first { !beforeWarm.contains($0.request.id) })
        let warmDocument = try JSONDecoder().decode(Document.self,
            from: Data(try XCTUnwrap(warm.request.source.metadata["otzaria.annotation.v1"]).utf8))
        XCTAssertEqual(warmDocument.annotationID, rowID)
        XCTAssertEqual(warm.request.source.kind, "native-annotation")
        XCTAssertEqual(warm.request.operation, "insert")
        XCTAssertEqual(warm.request.source.documentText, first + "\n" + second)
        let launch = try richState(rowID: rowID, databasePath: warmDocument.profile)
        XCTAssertGreaterThan(launch.revision, 0, "Leaving the app must save the complete native launch baseline")

        // Prepare the producer's draft before switching apps. The URL return
        // stays pending until after the independent edit in the original host.
        let warmText = "MiniApps rich warm שלום " + UUID().uuidString
        try typeActualStudioResult(warmText, producer: producer)
        app.activate()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        host = try await richHost()
        let newerSecond = "Newer unsaved rich Beta שלום " + UUID().uuidString
        let other = try await richBody(second, host: host)
        tap(other); other.typeKey("a", modifierFlags: .command); other.typeText(newerSecond)
        // The original collection shrinks behind the iPad keyboard while
        // editing. Finish keyboard interaction before checking the native block.
        let hideEditedKeyboard = app.keyboards.buttons["Hide keyboard"]
        try await requireNativeCondition(timeout: 15) {
            hideEditedKeyboard.exists && hideEditedKeyboard.isHittable
        }
        tap(hideEditedKeyboard)
        try await requireNativeCondition(timeout: 15) { !keyboard.exists }
        host = try await richHost()
        _ = try await richBody(newerSecond, host: host)
        XCTAssertEqual(try richState(rowID: rowID, databasePath: warmDocument.profile), launch,
            "The newer native draft is genuinely unsaved before the callback")
        producer.activate()
        XCTAssertTrue(producer.wait(for: .runningForeground, timeout: 30))
        XCTAssertEqual(producer.textViews["miniapps.textstudio.editor"].value as? String, warmText,
            "TextStudio must still hold its pending original result when the user returns to it")
        let expectedWarm = try expectedNativeBodies(request: warm.request, text: warmText,
            bodyOverrides: [second: newerSecond])
        try await returnActualStudioResult(producer)
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 60))
        try await requireNativeCondition(timeout: 60) {
            (try? self.records(in: shared).first { $0.request.id == warm.request.id }?.acknowledged) == true
        }
        host = try await richHost()
        try await assertNativeBodies(expectedWarm, host: host)
        let warmSaved = try richState(rowID: rowID, databasePath: warmDocument.profile)
        XCTAssertEqual(warmSaved.revision, launch.revision + 1)
        XCTAssertEqual(warmSaved.mutationID, warm.request.id)
        XCTAssertEqual(warmSaved.preview, expectedWarm.joined(separator: "\n"))
        XCTAssertNotEqual(warmSaved.bodySHA256, launch.bodySHA256)
        XCTAssertEqual(try persistedReceipt(requestID: warm.request.id,
            databasePath: warmDocument.profile).count, 1)
        retainScreenshot(app, named: "miniapps-rich-warm-preserved-newer-native-block")
        attachRichState(warmSaved, name: "miniapps-rich-warm-native-archive")

        // A second launch records a fresh native baseline, then the source is
        // terminated. No manual launch assists the callback or remount.
        _ = try await richBody(expectedWarm[0], host: host)
        let beforeCold = Set(try records(in: shared).map { $0.request.id })
        tap(app.buttons["annotation-expanded-editor-miniapps"])
        try await confirmOriginalMiniAppsSave()
        try await openActualTextStudio(producer)
        let cold = try XCTUnwrap(try records(in: shared).first { !beforeCold.contains($0.request.id) })
        let coldDocument = try JSONDecoder().decode(Document.self,
            from: Data(try XCTUnwrap(cold.request.source.metadata["otzaria.annotation.v1"]).utf8))
        XCTAssertEqual(coldDocument.annotationID, rowID)
        XCTAssertEqual(coldDocument.annotationUUID, warmDocument.annotationUUID)
        XCTAssertEqual(coldDocument.profile, warmDocument.profile)
        XCTAssertEqual(cold.request.source.kind, "native-annotation")
        XCTAssertEqual(cold.request.source.documentText, expectedWarm.joined(separator: "\n"))
        XCTAssertEqual(cold.request.operation, "insert")
        let coldBaseline = try richState(rowID: rowID, databasePath: coldDocument.profile)
        XCTAssertEqual(coldBaseline.revision, warmSaved.revision + 1)
        let coldText = "MiniApps rich cold שלום " + UUID().uuidString
        try typeActualStudioResult(coldText, producer: producer)
        let expectedCold = try expectedNativeBodies(request: cold.request, text: coldText)
        app.terminate()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 20))
        XCTAssertTrue(producer.wait(for: .runningForeground, timeout: 15))
        try await returnActualStudioResult(producer)
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 90),
            "Only the actual MiniApps callback may cold-launch the original source")
        try await requireNativeCondition(timeout: 60) {
            (try? self.records(in: shared).first { $0.request.id == cold.request.id }?.acknowledged) == true
        }
        host = try await richHost()
        try await assertNativeBodies(expectedCold, host: host)
        let coldSaved = try richState(rowID: rowID, databasePath: coldDocument.profile)
        XCTAssertEqual(coldSaved.revision, coldBaseline.revision + 1)
        XCTAssertEqual(coldSaved.mutationID, cold.request.id)
        XCTAssertEqual(coldSaved.preview, expectedCold.joined(separator: "\n"))
        XCTAssertTrue(expectedCold.contains(newerSecond))
        XCTAssertEqual(try persistedReceipt(requestID: cold.request.id,
            databasePath: coldDocument.profile).count, 1)
        XCTAssertEqual(try persistedReceipt(requestID: warm.request.id,
            databasePath: warmDocument.profile).count, 1)
        retainScreenshot(app, named: "miniapps-rich-cold-native-remount")
        attachRichState(coldSaved, name: "miniapps-rich-cold-native-archive")

        // Repeat the actual acknowledged callback URL; never fabricate a result.
        var callback = try XCTUnwrap(URLComponents(url: try XCTUnwrap(cold.request.callbacks.success),
            resolvingAgainstBaseURL: false))
        callback.queryItems = (callback.queryItems ?? []) + [
            .init(name: "request", value: cold.request.id.uuidString)
        ]
        retainScreenshot(app, named: "miniapps-rich-before-duplicate-callback")
        XCUIDevice.shared.press(.home)
        // Deliver through the OS. XCUIApplication.open is launch-equivalent and
        // would replace a warm replay with an unintended process relaunch.
        XCUIDevice.shared.system.open(try XCTUnwrap(callback.url))
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 60))
        retainScreenshot(app, named: "miniapps-rich-duplicate-callback")
        XCTAssertEqual(try richState(rowID: rowID, databasePath: coldDocument.profile), coldSaved,
            "A duplicate callback must not create another native revision or rewrite its archive")
        XCTAssertEqual(try persistedReceipt(requestID: cold.request.id,
            databasePath: coldDocument.profile).count, 1)
    }


    /// A second independent original-app selector. It imports the committed real
    /// MiniApp through the producer UI and never writes document/result fixtures.
    @MainActor
    func testOriginalNativeFilesRoundTripAndReplayAfterColdReopen() async throws {
        XCTAssertTrue(isPad)
        executionTimeAllowance = 1200
        let shared = URL(fileURLWithPath: try XCTUnwrap(
            ProcessInfo.processInfo.environment["MINIAPPS_NATIVE_SHARED_GROUP"]
        )).appendingPathComponent("MiniAppsBridge/v1", isDirectory: true)
        let archive = URL(fileURLWithPath: try XCTUnwrap(
            ProcessInfo.processInfo.environment["MINIAPPS_FILE_WORKSHOP_ARCHIVE"]))
        XCTAssertEqual(try fileSHA256(archive),
            ProcessInfo.processInfo.environment["MINIAPPS_FILE_WORKSHOP_SHA256"])
        let producer = XCUIApplication(bundleIdentifier: "com.itorah.hanlinminiapps")
        producer.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        producer.launch()
        retainImageOriginProcess(producer, bundle: "com.itorah.hanlinminiapps", phase: "producer-launch")
        XCTAssertTrue(producer.wait(for: .runningForeground, timeout: 30))
        try await installActualFileWorkshop(producer)

        XCUIDevice.shared.orientation = .landscapeLeft
        launchReader(scenario: "readerDetail", backend: "otzaria", language: "en", recordViewport: true)
        XCTAssertFalse(app.launchArguments.contains("-smokeBypassBootstrap"))
        assertReaderHasText()
        let corpus = try sourceCorpusDatabase()
        let originalCorpus = try fileSHA256(corpus)
        try await openAnnotations()
        let previous = Set(annotationRows().allElementsBoundByIndex.map(\.identifier))
        tap(app.navigationBars["Annotations"].buttons["Close"])
        tap(try originalStudyToolsActionInWindow())
        let tools = app.segmentedControls["torah-inspector-tools"]
        XCTAssertTrue(tools.waitForExistence(timeout: 15))
        tap(tools.buttons["Notes"])
        tap(app.buttons["torah-inspector-add-note"])
        let quick = app.textViews["annotation-note-text"]
        XCTAssertTrue(quick.waitForExistence(timeout: 15))
        let sourceText = "OriginalAttachment" + UUID().uuidString.replacingOccurrences(of: "-", with: "")
        tap(quick); quick.typeText(sourceText)
        XCTAssertEqual(quick.value as? String, sourceText, "The original compact editor must receive the seed text")
        tap(app.buttons["annotation-save-toolbar"])
        try await requireNativeCondition(timeout: 30) { !quick.exists }
        tap(app.buttons["torah-inspector-close"])
        try await openAnnotations()
        try await requireNativeCondition(timeout: 20) {
            self.annotationRows().allElementsBoundByIndex.filter { !previous.contains($0.identifier) }.count == 1
        }
        let row = try XCTUnwrap(annotationRows().allElementsBoundByIndex.first { !previous.contains($0.identifier) })
        let rowID = try XCTUnwrap(Int64(row.identifier.dropFirst("original-book-annotation-".count)))
        let rowIdentifier = row.identifier
        editAnnotation(row)
        XCTAssertTrue(quick.waitForExistence(timeout: 15))
        XCTAssertEqual(quick.value as? String, sourceText, "The original compact editor must reload the saved seed text")
        try await openActualRichEditor()
        let fileHost = try await richHost()
        _ = try await richBody(sourceText, host: fileHost)

        // No attachment is seeded. The user creates it in the actual NativeScript editor.
        let first = try await launchActualFileWorkshop(producer, shared: shared)
        XCTAssertTrue(first.request.inputs.filter { $0.kind == "file" }.isEmpty)
        let document = try JSONDecoder().decode(Document.self, from:
            Data(try XCTUnwrap(first.request.source.metadata["otzaria.annotation.v1"]).utf8))
        XCTAssertEqual(document.annotationID, rowID)
        let firstBaseline = try richState(rowID: rowID, databasePath: document.profile)
        let firstText = "NativeFile" + UUID().uuidString.replacingOccurrences(of: "-", with: "")
        let firstEditor = try await actualFileEditor(producer)
        XCTAssertEqual(firstEditor.value as? String, sourceText,
            "The actual MiniApp starts the new file from the captured source text")
        tapFileWorkshop(firstEditor, producer: producer)
        firstEditor.doubleTap()
        let firstMenuCut = producer.menuItems["Cut"].firstMatch
        let firstCut = firstMenuCut.exists ? firstMenuCut : producer.buttons["Cut"].firstMatch
        XCTAssertTrue(firstCut.waitForExistence(timeout: 10) && firstCut.isHittable)
        retainScreenshot(producer, named: "file-workshop-source-text-native-cut")
        tapFileWorkshop(firstCut, producer: producer)
        try await requireNativeCondition(timeout: 15) { firstEditor.value as? String == "" }
        firstEditor.typeText(firstText)
        XCTAssertEqual(firstEditor.value as? String, firstText)
        retainScreenshot(producer, named: "file-workshop-real-new-file-before-return")
        try await pressFileWorkshopAction("fileworkshop.return", producer: producer)
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 90))
        _ = try await richHost()
        let firstCompleted = try await acknowledgedFileRecord(first.request.id, shared: shared)
        let firstResult = try XCTUnwrap(firstCompleted.result)
        XCTAssertEqual(firstResult.status, "success")
        XCTAssertEqual(firstResult.metadata?["fileMode"], "new-utf8")
        let firstFile = try XCTUnwrap(firstResult.items.first)
        XCTAssertEqual(firstResult.items.count, 1)
        XCTAssertEqual(firstFile.name, "document.txt")
        XCTAssertEqual(try actualSharedFile(firstFile, shared: shared), Data(firstText.utf8))
        let firstSaved = try richState(rowID: rowID, databasePath: document.profile)
        XCTAssertEqual(firstSaved.revision, firstBaseline.revision + 1)
        XCTAssertEqual(firstSaved.mutationID, first.request.id)
        XCTAssertEqual(try persistedReceipt(requestID: first.request.id, databasePath: document.profile).count, 1)
        attachRichState(firstSaved, name: "file-workshop-first-native-archive")

        // Cold source reopen uses the saved native archive. The original SDK must
        // export that native file block into a new real Bridge request.
        app.terminate()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 20))
        launchReader(scenario: "readerDetail", backend: "otzaria", language: "en", recordViewport: true)
        assertReaderHasText()
        try await openAnnotations()
        let reopened = annotationRows().matching(identifier: rowIdentifier).firstMatch
        XCTAssertTrue(reopened.waitForExistence(timeout: 30))
        editAnnotation(reopened)
        try await openActualRichEditor()
        let second = try await launchActualFileWorkshop(producer, shared: shared)
        XCTAssertEqual(second.request.source.documentID, first.request.source.documentID)
        let secondInputs = second.request.inputs.filter { $0.kind == "file" }
        XCTAssertEqual(secondInputs.count, 1)
        XCTAssertEqual(try actualSharedFile(XCTUnwrap(secondInputs.first), shared: shared), Data(firstText.utf8))
        try assertOriginalFileBlockMapping(second.request, count: 1)
        let secondEditor = try await actualFileEditor(producer)
        try await requireNativeCondition(timeout: 30) { secondEditor.value as? String == firstText }
        // The original first value is one complete word. UIKit's visible Cut
        // action proves selection; Command-A alone is not selection evidence.
        secondEditor.doubleTap()
        let menuCut = producer.menuItems["Cut"].firstMatch
        let cut = menuCut.exists ? menuCut : producer.buttons["Cut"].firstMatch
        XCTAssertTrue(cut.waitForExistence(timeout: 10) && cut.isHittable)
        retainScreenshot(producer, named: "file-workshop-original-uikit-cut")
        tapFileWorkshop(cut, producer: producer)
        try await requireNativeCondition(timeout: 15) { secondEditor.value as? String == "" }
        let secondText = "קובץ בעברית\n" + UUID().uuidString + "\nNative file bytes"
        secondEditor.typeText(secondText)
        XCTAssertEqual(secondEditor.value as? String, secondText)
        let secondBaseline = try richState(rowID: rowID, databasePath: document.profile)
        app.terminate()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 20))
        retainScreenshot(producer, named: "file-workshop-real-utf8-file-before-cold-return")
        try await pressFileWorkshopAction("fileworkshop.return", producer: producer)
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 90),
            "Only the real file callback may cold launch the original source app")
        let secondCompleted = try await acknowledgedFileRecord(second.request.id, shared: shared)
        _ = try await richHost()
        let secondResult = try XCTUnwrap(secondCompleted.result)
        XCTAssertEqual(secondResult.status, "success")
        XCTAssertEqual(secondResult.metadata?["fileMode"], "edited-utf8")
        XCTAssertEqual(secondResult.items.count, 1)
        let secondFile = try XCTUnwrap(secondResult.items.first)
        XCTAssertEqual(secondFile.name, firstFile.name,
            "Two original native blocks may have the same display filename")
        XCTAssertNotEqual(secondFile.attachmentID, firstFile.attachmentID)
        XCTAssertEqual(try actualSharedFile(secondFile, shared: shared), Data(secondText.utf8))
        let secondSaved = try richState(rowID: rowID, databasePath: document.profile)
        XCTAssertEqual(secondSaved.revision, secondBaseline.revision + 1)
        XCTAssertEqual(secondSaved.mutationID, second.request.id)
        XCTAssertEqual(try persistedReceipt(requestID: second.request.id, databasePath: document.profile).count, 1)
        attachRichState(secondSaved, name: "file-workshop-second-cold-native-archive")

        // Read both real native file blocks back through FileDownload + Bridge +
        // the original runtime, then cancel without changing canonical content.
        let third = try await launchActualFileWorkshop(producer, shared: shared)
        let thirdFiles = third.request.inputs.filter { $0.kind == "file" }
        XCTAssertEqual(thirdFiles.count, 2)
        try assertOriginalFileBlockMapping(third.request, count: 2)
        let contents = try thirdFiles.map { try actualSharedFile($0, shared: shared) }
        XCTAssertEqual(Set(contents), Set([Data(firstText.utf8), Data(secondText.utf8)]))
        for item in thirdFiles {
            let identifier = try XCTUnwrap(item.attachmentID).uuidString
            let action = producer.buttons["fileworkshop.source-" + identifier]
            try await revealFileWorkshopElement(action, producer: producer, upwards: false)
            tapFileWorkshop(action, producer: producer)
            let editor = try await actualFileEditor(producer)
            let expected = try XCTUnwrap(String(data: actualSharedFile(item, shared: shared), encoding: .utf8))
            try await requireNativeCondition(timeout: 30) { editor.value as? String == expected }
            retainScreenshot(producer, named: "file-workshop-native-byte-readback-" + identifier)
        }
        let beforeCancel = try richState(rowID: rowID, databasePath: document.profile)
        try await pressFileWorkshopAction("fileworkshop.cancel", producer: producer)
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 90))
        let cancelled = try await acknowledgedFileRecord(third.request.id, shared: shared)
        XCTAssertEqual(cancelled.result?.status, "cancelled")
        XCTAssertTrue(cancelled.result?.items.isEmpty == true)
        XCTAssertEqual(try richState(rowID: rowID, databasePath: document.profile), beforeCancel)

        var callback = try XCTUnwrap(URLComponents(url: XCTUnwrap(second.request.callbacks.success),
            resolvingAgainstBaseURL: false))
        callback.queryItems = (callback.queryItems ?? []) + [.init(name: "request", value: second.request.id.uuidString)]
        XCUIDevice.shared.press(.home)
        XCUIDevice.shared.system.open(try XCTUnwrap(callback.url))
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 60))
        XCTAssertEqual(try richState(rowID: rowID, databasePath: document.profile), beforeCancel,
            "A repeated file callback must not rewrite the archive or create duplicate native file blocks")
        XCTAssertEqual(try persistedReceipt(requestID: first.request.id, databasePath: document.profile).count, 1)
        XCTAssertEqual(try persistedReceipt(requestID: second.request.id, databasePath: document.profile).count, 1)
        XCTAssertEqual(try fileSHA256(corpus), originalCorpus)
        retainScreenshot(app, named: "file-workshop-original-editor-after-duplicate")
        try await verifyPlainNoteFileReturnAndSharing(producer, shared: shared)
        XCTAssertEqual(try fileSHA256(corpus), originalCorpus)
    }

    @MainActor
    private func verifyPlainNoteFileReturnAndSharing(_ producer: XCUIApplication, shared: URL) async throws {
        // The legacy note stays plain. Its actual private file and original
        // activity UI must remain usable after transport ACK and process exit.
        app.terminate()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 20))
        launchReader(scenario: "readerDetail", backend: "otzaria", language: "en", recordViewport: true)
        assertReaderHasText()
        try await openAnnotations()
        let previous = Set(annotationRows().allElementsBoundByIndex.map(\.identifier))
        tap(app.navigationBars["Annotations"].buttons["Close"])
        tap(try originalStudyToolsActionInWindow())
        let tools = app.segmentedControls["torah-inspector-tools"]
        XCTAssertTrue(tools.waitForExistence(timeout: 15))
        tap(tools.buttons["Notes"])
        tap(app.buttons["torah-inspector-add-note"])
        let note = app.textViews["annotation-note-text"]
        XCTAssertTrue(note.waitForExistence(timeout: 15))
        let fileText = "LegacyFile" + UUID().uuidString.replacingOccurrences(of: "-", with: "")
        tap(note); note.typeText(fileText)
        tap(app.buttons["annotation-save-toolbar"])
        try await requireNativeCondition(timeout: 30) { !note.exists }
        tap(app.buttons["torah-inspector-close"])
        try await openAnnotations()
        try await requireNativeCondition(timeout: 20) {
            self.annotationRows().allElementsBoundByIndex.filter { !previous.contains($0.identifier) }.count == 1
        }
        let row = try XCTUnwrap(annotationRows().allElementsBoundByIndex.first { !previous.contains($0.identifier) })
        let rowID = try XCTUnwrap(Int64(row.identifier.dropFirst("original-book-annotation-".count)))
        let rowIdentifier = row.identifier
        editAnnotation(row)
        XCTAssertTrue(note.waitForExistence(timeout: 15))
        XCTAssertEqual(note.value as? String, fileText)
        XCTAssertFalse(app.buttons["otzaria-note-share-files"].exists)
        let request = try await launchActualFileWorkshop(producer, shared: shared, nativeEditor: false)
        XCTAssertTrue(request.request.inputs.filter { $0.kind == "file" }.isEmpty)
        let document = try JSONDecoder().decode(Document.self, from:
            Data(try XCTUnwrap(request.request.source.metadata["otzaria.annotation.v1"]).utf8))
        XCTAssertEqual(document.annotationID, rowID)
        XCTAssertFalse(document.isReaderSelection)
        let originalState = try savedMiniAppsLaunchState(rowID: rowID, databasePath: document.profile)
        let editor = try await actualFileEditor(producer)
        XCTAssertEqual(editor.value as? String, fileText)
        retainScreenshot(producer, named: "file-workshop-legacy-note-actual-new-file")
        try await pressFileWorkshopAction("fileworkshop.return", producer: producer)
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 90))
        let completed = try await acknowledgedFileRecord(request.request.id, shared: shared)
        let result = try XCTUnwrap(completed.result)
        XCTAssertEqual(result.status, "success")
        XCTAssertEqual(result.metadata?["fileMode"], "new-utf8")
        XCTAssertEqual(result.items.count, 1)
        let file = try XCTUnwrap(result.items.first)
        let bytes = Data(fileText.utf8)
        XCTAssertEqual(try actualSharedFile(file, shared: shared), bytes)
        let saved = try persistedReceipt(requestID: request.request.id, databasePath: document.profile)
        XCTAssertEqual(saved.annotationID, rowID)
        XCTAssertEqual(saved.annotationUUID, document.annotationUUID)
        XCTAssertEqual(saved.count, 1)
        XCTAssertTrue(note.waitForExistence(timeout: 30))
        XCTAssertEqual(note.value as? String, saved.note)
        let original = document.draftNote as NSString
        let insertion = request.request.source.selection.map { $0.location + $0.length } ?? original.length
        XCTAssertEqual(request.request.source.selection?.length ?? 0, 0)
        let length = (saved.note as NSString).length - original.length
        XCTAssertGreaterThan(length, 0)
        let retainedURL = try XCTUnwrap(URL(string: (saved.note as NSString).substring(
            with: NSRange(location: insertion, length: length))))
        XCTAssertTrue(retainedURL.isFileURL)
        XCTAssertEqual(retainedURL.lastPathComponent, try XCTUnwrap(file.attachmentID).uuidString + "-document.txt")
        XCTAssertEqual(retainedURL.deletingLastPathComponent().lastPathComponent, request.request.id.uuidString)
        XCTAssertEqual(retainedURL.deletingLastPathComponent().deletingLastPathComponent().lastPathComponent, "MiniApps")
        XCTAssertEqual(saved.note, original.replacingCharacters(
            in: NSRange(location: insertion, length: 0), with: retainedURL.absoluteString))
        XCTAssertEqual(try Data(contentsOf: retainedURL), bytes)
        let savedState = try savedMiniAppsLaunchState(rowID: rowID, databasePath: document.profile)
        XCTAssertEqual(savedState.filter { $0.first == "version" }, originalState.filter { $0.first == "version" },
            "Returning a file must not convert the original plain note to a native archive")
        attachReceipt(saved, requestID: request.request.id, name: "file-workshop-legacy-durable-file-receipt")

        app.terminate()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 20))
        launchReader(scenario: "readerDetail", backend: "otzaria", language: "en", recordViewport: true)
        assertReaderHasText()
        try await openAnnotations()
        let reopened = annotationRows().matching(identifier: rowIdentifier).firstMatch
        XCTAssertTrue(reopened.waitForExistence(timeout: 30))
        editAnnotation(reopened)
        XCTAssertTrue(note.waitForExistence(timeout: 20))
        XCTAssertEqual(note.value as? String, saved.note)
        XCTAssertEqual(try Data(contentsOf: retainedURL), bytes)
        let share = app.buttons["otzaria-note-share-files"]
        XCTAssertTrue(share.waitForExistence(timeout: 20) && share.isHittable)
        tap(share)
        let activity = app.descendants(matching: .any)["otzaria-note-retained-files-share"]
        XCTAssertTrue(activity.waitForExistence(timeout: 20),
            "The original UIActivityViewController must present the retained actual file")
        let filename = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "document.txt")).firstMatch
        XCTAssertTrue(filename.waitForExistence(timeout: 20))
        retainScreenshot(app, named: "otzaria-legacy-retained-file-original-share-after-cold-reopen")
        let hierarchy = XCTAttachment(string: app.debugDescription)
        hierarchy.name = "otzaria-legacy-retained-file-original-share-accessibility"
        hierarchy.lifetime = .keepAlways; add(hierarchy)
        XCTAssertEqual(try savedMiniAppsLaunchState(rowID: rowID, databasePath: document.profile), savedState)

        // Close the original share presentation by ending this source process,
        // then deliver the exact real callback once more through the OS.
        app.terminate()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 20))
        var callback = try XCTUnwrap(URLComponents(url: XCTUnwrap(request.request.callbacks.success),
            resolvingAgainstBaseURL: false))
        callback.queryItems = (callback.queryItems ?? []) + [.init(name: "request", value: request.request.id.uuidString)]
        XCUIDevice.shared.system.open(try XCTUnwrap(callback.url))
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 60))
        XCTAssertEqual(try savedMiniAppsLaunchState(rowID: rowID, databasePath: document.profile), savedState)
        XCTAssertEqual(try persistedReceipt(requestID: request.request.id, databasePath: document.profile).count, 1)
        XCTAssertEqual(try Data(contentsOf: retainedURL), bytes)
        let proof: [String: Any] = ["requestID": request.request.id.uuidString,
            "annotationID": rowID, "annotationUUID": document.annotationUUID,
            "retainedFileURL": retainedURL.absoluteString, "bytes": bytes.count,
            "sha256": SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined(),
            "plainFormatPreserved": true, "originalShareAfterColdReopen": true,
            "duplicateCallbackDidNotRewriteNote": true]
        let attachment = XCTAttachment(data: try JSONSerialization.data(withJSONObject: proof, options: [.sortedKeys]),
            uniformTypeIdentifier: "public.json")
        attachment.name = "otzaria-legacy-real-file-sharing-and-replay"
        attachment.lifetime = .keepAlways; add(attachment)
    }

    @MainActor
    private func openActualRichEditor() async throws {
        let open = app.buttons["annotation-expanded-editor-open"]
        try await requireNativeCondition(timeout: 30) { open.exists && open.isEnabled }
        tap(open)
        _ = try await richHost()
    }

    @MainActor
    private func tapFileWorkshop(_ element: XCUIElement, producer: XCUIApplication) {
        XCTAssertEqual(producer.state, .runningForeground)
        XCTAssertTrue(element.exists && element.isHittable)
        element.tap()
    }

    @MainActor
    private func installActualFileWorkshop(_ producer: XCUIApplication) async throws {
        let card = producer.buttons["hanlin-package-card-File Workshop"].firstMatch
        XCTAssertFalse(card.exists, "Use the owned fresh simulator and perform the actual import")
        let add = producer.buttons["hanlin-apps-add"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 40)); tapFileWorkshop(add, producer: producer)
        let importPackage = producer.buttons["hanlin-import-script-package"].firstMatch
        XCTAssertTrue(importPackage.waitForExistence(timeout: 15)); tapFileWorkshop(importPackage, producer: producer)
        let list = producer.collectionViews["hanlin-package-import-list"].firstMatch
        XCTAssertTrue(list.waitForExistence(timeout: 15))
        let archive = producer.buttons["FileWorkshop"].firstMatch
        for _ in 0..<10 { if archive.exists && archive.isHittable { break }; list.swipeUp() }
        XCTAssertTrue(archive.exists && archive.isHittable); tapFileWorkshop(archive, producer: producer)
        let install = producer.buttons["hanlin-package-install"].firstMatch
        XCTAssertTrue(install.waitForExistence(timeout: 30) && install.isEnabled); tapFileWorkshop(install, producer: producer)
        XCTAssertTrue(install.waitForNonExistence(timeout: 60))
        let done = producer.buttons["hanlin-package-import-done"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 15)); tapFileWorkshop(done, producer: producer)
        let close = producer.buttons["hanlin-apps-add-done"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 15)); tapFileWorkshop(close, producer: producer)
        for _ in 0..<10 { if card.exists { break }; producer.swipeUp() }
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        retainScreenshot(producer, named: "file-workshop-original-import-completed")
    }

    /// The add-ons row follows the original fields, below the keyboard on small sheets.
    @MainActor
    private func revealAddOns() {
        let row = app.buttons["otzaria-note-miniapps"]
        for _ in 0..<4 where !(row.exists && row.isHittable) { app.swipeUp() }
    }

    @MainActor
    private func launchActualFileWorkshop(_ producer: XCUIApplication, shared: URL,
                                          nativeEditor: Bool = true) async throws -> Record {
        let before = Set(try records(in: shared).map { $0.request.id })
        if !nativeEditor { revealAddOns() }
        tap(app.buttons[nativeEditor ? "annotation-expanded-editor-miniapps" : "otzaria-note-miniapps"])
        if nativeEditor { try await confirmOriginalMiniAppsSave() }
        let launch = app.buttons["miniapps-launch-org.itorah.miniapps.fileworkshop"]
        if !launch.waitForExistence(timeout: 3) { tap(app.buttons["miniapps-more"]) }
        XCTAssertTrue(launch.waitForExistence(timeout: 30) && launch.isHittable); tap(launch)
        XCTAssertTrue(producer.wait(for: .runningForeground, timeout: 60))
        _ = try await actualFileEditor(producer)
        let additions = try records(in: shared).filter { !before.contains($0.request.id) }
        XCTAssertEqual(additions.count, 1)
        let record = try XCTUnwrap(additions.first)
        XCTAssertEqual(record.request.appID, "org.itorah.miniapps.fileworkshop")
        XCTAssertEqual(record.request.source.appID, "com.davidpovarsky.chavrusatext")
        XCTAssertEqual(record.request.source.kind, nativeEditor ? "native-annotation" : "annotation")
        XCTAssertNil(record.result); XCTAssertFalse(record.acknowledged)
        return record
    }

    @MainActor
    private func actualFileEditor(_ producer: XCUIApplication) async throws -> XCUIElement {
        let editors = producer.textViews.matching(identifier: "fileworkshop.editor")
        try await requireNativeCondition(timeout: 60) {
            editors.allElementsBoundByIndex.filter { $0.isHittable }.count == 1
        }
        return try XCTUnwrap(editors.allElementsBoundByIndex.first { $0.isHittable })
    }

    @MainActor
    private func revealFileWorkshopElement(_ element: XCUIElement, producer: XCUIApplication,
                                           upwards: Bool) async throws {
        for _ in 0..<8 {
            if element.exists && element.isHittable { break }
            if upwards { producer.swipeUp() } else { producer.swipeDown() }
        }
        XCTAssertTrue(element.exists && element.isHittable)
    }

    @MainActor
    private func pressFileWorkshopAction(_ identifier: String, producer: XCUIApplication) async throws {
        let action = producer.buttons[identifier]
        try await revealFileWorkshopElement(action, producer: producer, upwards: true)
        tapFileWorkshop(action, producer: producer)
    }

    @MainActor
    private func acknowledgedFileRecord(_ id: UUID, shared: URL) async throws -> Record {
        try await requireNativeCondition(timeout: 90) {
            (try? self.records(in: shared).first { $0.request.id == id }?.acknowledged) == true
        }
        return try XCTUnwrap(try records(in: shared).first { $0.request.id == id })
    }

    private func actualSharedFile(_ content: Content, shared: URL) throws -> Data {
        XCTAssertEqual(content.kind, "file")
        XCTAssertNil(content.text)
        let id = try XCTUnwrap(content.attachmentID)
        return try Data(contentsOf: shared.appendingPathComponent("attachments", isDirectory: true)
            .appendingPathComponent(id.uuidString.lowercased()))
    }

    private func assertOriginalFileBlockMapping(_ request: Request, count: Int) throws {
        let json = try XCTUnwrap(request.source.metadata["otzaria.original-editor.files.v1"])
        let mapping = try JSONDecoder().decode([String: String].self, from: Data(json.utf8))
        XCTAssertEqual(mapping.count, count)
        XCTAssertEqual(Set(mapping.values).count, count)
        XCTAssertEqual(Set(mapping.keys.compactMap(UUID.init(uuidString:))),
            Set(request.inputs.filter { $0.kind == "file" }.compactMap(\.attachmentID)))
    }

    @MainActor
    private func openActualTextStudio(_ producer: XCUIApplication) async throws {
        let action = app.buttons["miniapps-launch-nativeapp.textstudio"]
        if !action.waitForExistence(timeout: 3) { tap(app.buttons["miniapps-more"]) }
        XCTAssertTrue(action.waitForExistence(timeout: 30) && action.isHittable)
        tap(action)
        XCTAssertTrue(producer.wait(for: .runningForeground, timeout: 30))
        let editors = producer.textViews.matching(identifier: "miniapps.textstudio.editor")
        XCTAssertTrue(editors.firstMatch.waitForExistence(timeout: 30))
        XCTAssertEqual(editors.count, 1)
        XCTAssertEqual(editors.firstMatch.value as? String ?? "", "")
    }

    @MainActor
    private func typeActualStudioResult(_ text: String, producer: XCUIApplication) throws {
        let editor = producer.textViews["miniapps.textstudio.editor"]
        XCTAssertTrue(editor.exists && editor.isHittable)
        XCTAssertEqual(editor.value as? String, "", "An original TextStudio request starts with an empty result")
        if !editor.hasFocus { editor.tap() }
        editor.typeText(text)
        XCTAssertEqual(editor.value as? String, text)
        XCTAssertTrue(producer.buttons["miniapps.textstudio.return"].isHittable)
    }

    @MainActor
    private func returnActualStudioResult(_ producer: XCUIApplication) async throws {
        let button = producer.buttons["miniapps.textstudio.return"]
        let window = producer.windows.firstMatch
        try await requireNativeCondition(timeout: 15) {
            guard window.exists, button.exists, button.isHittable, button.isEnabled else { return false }
            let frame = button.frame
            return !frame.isEmpty && window.frame.contains(CGPoint(x: frame.midX, y: frame.midY))
        }
        button.tap()
    }

    private func expectedNativeBodies(request: Request, text: String,
                                      bodyOverrides: [String: String] = [:]) throws -> [String] {
        let context = try JSONDecoder().decode(NativeContext.self, from:
            Data(try XCTUnwrap(request.source.metadata["otzaria.original-editor.miniapps.v1"]).utf8))
        let nodes = context.nodes.filter { $0.bodyText != nil }
        XCTAssertEqual(context.documentText, nodes.compactMap(\.bodyText).joined(separator: "\n"))
        var bodies = nodes.compactMap(\.bodyText).map { bodyOverrides[$0] ?? $0 }
        if context.blockIDs.isEmpty {
            XCTAssertNil(context.selectionLocation); XCTAssertNil(context.selectionLength)
            bodies.append(text)
        } else {
            XCTAssertEqual(context.blockIDs.count, 1)
            let index = try XCTUnwrap(nodes.firstIndex { $0.id == context.blockIDs.first })
            XCTAssertEqual(index, 0, "The actual first native body owns the selected insertion")
            let location = try XCTUnwrap(context.selectionLocation)
            let length = try XCTUnwrap(context.selectionLength)
            XCTAssertEqual(length, 0)
            let range = try XCTUnwrap(Range(NSRange(location: location, length: length), in: bodies[index]))
            bodies[index].insert(contentsOf: text, at: range.upperBound)
        }
        return bodies
    }

    @MainActor
    private func requireNativeCondition(timeout: TimeInterval,
                                        file: StaticString = #filePath, line: UInt = #line,
                                        condition: @escaping @MainActor () throws -> Bool) async throws {
        let satisfied = try await waitUntil(timeout: timeout, condition: condition)
        if !satisfied {
            retainScreenshot(app, named: "miniapps-native-condition-failure-\(line)")
        }
        XCTAssertTrue(satisfied, "The actual native condition did not become true", file: file, line: line)
    }

    @MainActor
    private func richHost() async throws -> XCUIElement {
        let hosts = app.descendants(matching: .any).matching(identifier: "annotation-expanded-editor-host")
        let save = app.buttons["annotation-expanded-editor-save"]
        try await requireNativeCondition(timeout: 120) {
            hosts.count == 1 && save.exists && save.isEnabled
        }
        XCTAssertEqual(hosts.count, 1)
        XCTAssertFalse(app.staticTexts["The editor could not finish"].exists)
        return hosts.firstMatch
    }

    @MainActor
    private func richBody(_ text: String, host: XCUIElement) async throws -> XCUIElement {
        let bodies = host.textViews.matching(NSPredicate(format: "value == %@", text))
        let bodyList = host.collectionViews.firstMatch
        // A retained keyboard can leave the original collection near its bottom.
        // Scroll the mounted native editor until it exposes the exact body block.
        for _ in 0..<3 {
            if bodies.count == 1 && bodies.firstMatch.isHittable { break }
            guard bodyList.exists && bodyList.isHittable else { break }
            bodyList.swipeDown()
        }
        for _ in 0..<5 {
            if bodies.count == 1 && bodies.firstMatch.isHittable { break }
            guard bodyList.exists && bodyList.isHittable else { break }
            bodyList.swipeUp()
        }
        let ready = try await waitUntil(timeout: 15) { bodies.count == 1 && bodies.firstMatch.isHittable }
        if !ready {
            retainScreenshot(app, named: "miniapps-original-rich-body-not-ready")
            let hierarchy = XCTAttachment(string: host.debugDescription)
            hierarchy.name = "miniapps-original-expanded-host-accessibility"
            hierarchy.lifetime = .keepAlways
            add(hierarchy)
        }
        XCTAssertTrue(ready, "The exact original native body must be visible and hittable")
        XCTAssertEqual(bodies.count, 1)
        XCTAssertFalse(bodies.firstMatch.frame.isEmpty)
        return bodies.firstMatch
    }

    @MainActor
    private func assertNativeBodies(_ expected: [String], host: XCUIElement) async throws {
        XCTAssertEqual(Set(expected).count, expected.count)
        for text in expected { _ = try await richBody(text, host: host) }
        XCTAssertEqual(host.textViews.matching(NSPredicate(format: "value IN %@", expected)).count, expected.count,
            "The actual original editor must retain the separate native blocks")
    }


    @MainActor
    private func confirmOriginalMiniAppsSave() async throws {
        let title = app.staticTexts["Save before opening Mini Apps?"]
        let actions = app.buttons.matching(NSPredicate(format: "identifier == %@ OR label == %@",
            "annotation-miniapps-save-confirm", "Save and open Mini Apps"))
        try await requireNativeCondition(timeout: 15) { title.exists && actions.firstMatch.exists }
        let controls = actions.allElementsBoundByIndex.filter {
            $0.isEnabled && !$0.frame.isEmpty && app.windows.firstMatch.frame.contains($0.frame)
                && $0.frame.minY > title.frame.maxY
        }
        let frames = Set(controls.map { NSValue(cgRect: $0.frame) })
        if frames.count != 1 {
            let hierarchy = XCTAttachment(string: app.debugDescription)
            hierarchy.name = "miniapps-original-save-confirmation-accessibility"
            hierarchy.lifetime = .keepAlways
            add(hierarchy)
        }
        let confirm = try XCTUnwrap(frames.count == 1 ? controls.last : nil,
            "Require the single native confirmation below the original dialog title")
        try await requireNativeCondition(timeout: 15) { confirm.exists && confirm.isHittable }
        tap(confirm)
    }

    /// Actual original saved row and immutable versions, including a first note
    /// that has no rich version yet. This observer never creates a schema/row.
    private func savedMiniAppsLaunchState(rowID: Int64, databasePath: String) throws -> [[String?]] {
        var handle: OpaquePointer?
        XCTAssertEqual(sqlite3_open_v2(databasePath, &handle,
            SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX, nil), SQLITE_OK)
        let database = try XCTUnwrap(handle)
        defer { sqlite3_close(database) }
        XCTAssertEqual(sqlite3_db_readonly(database, "main"), 1)

        func rows(_ sql: String, bindRow: Bool = true) throws -> [[String?]] {
            var raw: OpaquePointer?
            XCTAssertEqual(sqlite3_prepare_v2(database, sql, -1, &raw, nil), SQLITE_OK)
            let statement = try XCTUnwrap(raw)
            defer { sqlite3_finalize(statement) }
            if bindRow { XCTAssertEqual(sqlite3_bind_int64(statement, 1, rowID), SQLITE_OK) }
            var result: [[String?]] = []
            while true {
                let status = sqlite3_step(statement)
                if status == SQLITE_DONE { break }
                XCTAssertEqual(status, SQLITE_ROW)
                guard status == SQLITE_ROW else { throw NSError(domain: "OriginalMiniAppsSQLiteRead", code: Int(status)) }
                var row: [String?] = []
                for column in 0..<sqlite3_column_count(statement) {
                    if sqlite3_column_type(statement, column) == SQLITE_NULL { row.append(nil); continue }
                    let pointer = try XCTUnwrap(sqlite3_column_text(statement, column))
                    let bytes = UnsafeBufferPointer(start: pointer, count: Int(sqlite3_column_bytes(statement, column)))
                    row.append(String(decoding: bytes, as: UTF8.self))
                }
                result.append(row)
            }
            return result
        }

        let note = try rows("SELECT 'annotation', ckRecordId, note, lastModified FROM annotations WHERE id = ?;")
        XCTAssertEqual(note.count, 1)
        let schema = try rows("""
            SELECT name FROM sqlite_master WHERE type = 'table'
              AND name IN ('otzaria_annotation_exchange_heads', 'otzaria_annotation_exchange_versions')
            ORDER BY name;
            """, bindRow: false)
        guard !schema.isEmpty else { return note }
        XCTAssertEqual(schema.count, 2)
        let versions = try rows("""
            SELECT 'version', h.revision, v.revision, v.payload_digest, v.payload_base64, v.mutation_id, v.source_digest
            FROM annotations a
            JOIN otzaria_annotation_exchange_heads h
              ON h.namespace = 'otzaria.local.annotation' AND lower(h.annotation_uuid) = lower(a.ckRecordId)
            JOIN otzaria_annotation_exchange_versions v
              ON v.namespace = h.namespace AND v.annotation_uuid = h.annotation_uuid
            WHERE a.id = ? ORDER BY v.revision;
            """)
        return note + versions
    }

    private func richState(rowID: Int64, databasePath: String) throws -> RichState {
        var connection: OpaquePointer?
        XCTAssertEqual(sqlite3_open_v2(databasePath, &connection,
            SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX, nil), SQLITE_OK)
        let database = try XCTUnwrap(connection)
        defer { sqlite3_close(database) }
        XCTAssertEqual(sqlite3_db_readonly(database, "main"), 1)
        let sql = """
            SELECT h.revision, v.mutation_id, v.payload_digest, v.payload_base64, a.note
            FROM annotations a
            JOIN otzaria_annotation_exchange_heads h
              ON h.namespace = 'otzaria.local.annotation' AND lower(h.annotation_uuid) = lower(a.ckRecordId)
            JOIN otzaria_annotation_exchange_versions v
              ON v.namespace = h.namespace AND v.annotation_uuid = h.annotation_uuid AND v.revision = h.revision
            WHERE a.id = ?;
            """
        var prepared: OpaquePointer?
        XCTAssertEqual(sqlite3_prepare_v2(database, sql, -1, &prepared, nil), SQLITE_OK)
        let statement = try XCTUnwrap(prepared)
        defer { sqlite3_finalize(statement) }
        XCTAssertEqual(sqlite3_bind_int64(statement, 1, rowID), SQLITE_OK)
        XCTAssertEqual(sqlite3_step(statement), SQLITE_ROW)
        func string(_ column: Int32) throws -> String {
            XCTAssertEqual(sqlite3_column_type(statement, column), SQLITE_TEXT)
            return String(cString: try XCTUnwrap(sqlite3_column_text(statement, column)))
        }
        let revision = sqlite3_column_int64(statement, 0)
        let mutationID = try XCTUnwrap(UUID(uuidString: try string(1)))
        let payloadDigest = try string(2)
        let encoded = try string(3)
        let preview = try string(4)
        XCTAssertEqual(sqlite3_step(statement), SQLITE_DONE)
        let payload = try XCTUnwrap(Data(base64Encoded: encoded))
        XCTAssertEqual(payload.base64EncodedString(), encoded)
        XCTAssertEqual(SHA256.hash(data: payload).map { String(format: "%02x", $0) }.joined(), payloadDigest)
        let envelope = try XCTUnwrap(JSONSerialization.jsonObject(with: payload) as? [String: Any])
        XCTAssertEqual(envelope["namespace"] as? String, "otzaria.local.annotation")
        XCTAssertEqual(envelope["textPreview"] as? String, preview)
        let rich = try XCTUnwrap(envelope["richBody"] as? [String: Any])
        XCTAssertEqual(rich["format"] as? String, "anytype.native-protobuf-archive")
        XCTAssertEqual(rich["formatVersion"] as? Int, 1)
        let body = try XCTUnwrap(Data(base64Encoded: try XCTUnwrap(rich["bytesBase64"] as? String)))
        XCTAssertEqual(body.prefix(8), Data([0x41, 0x54, 0x4f, 0x53, 0x4e, 0x41, 0x50, 0]))
        return .init(revision: revision, mutationID: mutationID, payloadSHA256: payloadDigest,
            bodySHA256: SHA256.hash(data: body).map { String(format: "%02x", $0) }.joined(),
            bodyBytes: body.count, preview: preview)
    }

    private func attachRichState(_ state: RichState, name: String) {
        let value: [String: Any] = ["revision": state.revision, "mutationID": state.mutationID.uuidString,
            "payloadSHA256": state.payloadSHA256, "bodySHA256": state.bodySHA256,
            "bodyBytes": state.bodyBytes, "preview": state.preview]
        guard let data = try? JSONSerialization.data(withJSONObject: value, options: [.sortedKeys]) else {
            XCTFail("Actual rich archive evidence is invalid"); return
        }
        let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.json")
        attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }

    @MainActor
    private func verifyReaderSelectionRoundTrip(producer: XCUIApplication, shared: URL,
                                               original: Document, expectedRows: Set<String>) async throws {
        let note = app.textViews["annotation-note-text"]
        tap(app.buttons["annotation-cancel-toolbar"])
        let originalEditorClosed = try await waitUntil(timeout: 20) { !note.exists }
        XCTAssertTrue(originalEditorClosed)
        let annotationsClose = app.navigationBars["Annotations"].buttons["Close"]
        if annotationsClose.exists { tap(annotationsClose) }
        assertReaderHasText()
        let reader = app.textViews["reader-text"]
        let renderedBefore = try XCTUnwrap(reader.value as? String)
        let corpus = try sourceCorpusDatabase()
        let beforeHash = try fileSHA256(corpus)
        let expectedHash = try XCTUnwrap(ProcessInfo.processInfo.environment["MINIAPPS_NATIVE_CORPUS_SHA256"])
        XCTAssertEqual(beforeHash, expectedHash, "Read the actual canonical miniTest10 corpus")
        let beforeRequests = Set(try records(in: shared).map { $0.request.id })

        try await openMiniAppsFromNativeReaderSelection(reader)
        let studio = app.buttons["miniapps-launch-nativeapp.textstudio"]
        if !studio.waitForExistence(timeout: 3) { tap(app.buttons["miniapps-more"]) }
        XCTAssertTrue(studio.waitForExistence(timeout: 15))
        retainScreenshot(app, named: "otzaria-reader-selection-miniapps-chooser")
        tap(studio)
        XCTAssertTrue(producer.wait(for: .runningForeground, timeout: 30))
        let editors = producer.textViews.matching(identifier: "miniapps.textstudio.editor")
        XCTAssertTrue(editors.firstMatch.waitForExistence(timeout: 30))
        XCTAssertEqual(editors.count, 1)
        let editor = editors.element(boundBy: 0)
        let pending = try XCTUnwrap(try records(in: shared).first { !beforeRequests.contains($0.request.id) })
        let document = try JSONDecoder().decode(Document.self, from:
            Data(try XCTUnwrap(pending.request.source.metadata["otzaria.annotation.v1"]).utf8))
        let selection = try XCTUnwrap(pending.request.source.selection)
        let sourceText = try XCTUnwrap(pending.request.source.documentText)
        XCTAssertEqual(pending.request.source.kind, "reader")
        XCTAssertEqual(pending.request.appID, "nativeapp.textstudio")
        XCTAssertEqual(pending.request.operation, "insert")
        XCTAssertTrue(document.isReaderSelection)
        XCTAssertNil(document.annotationID)
        XCTAssertNotEqual(document.annotationUUID, original.annotationUUID)
        XCTAssertEqual(document.profile, original.profile)
        XCTAssertEqual(document.bookID, original.bookID)
        XCTAssertGreaterThan(selection.length, 0)
        XCTAssertEqual(document.rangeLocation, selection.location)
        XCTAssertEqual(document.rangeLength, selection.length)
        let selectedRange = try XCTUnwrap(Range(NSRange(location: selection.location, length: selection.length),
                                               in: sourceText))
        XCTAssertEqual(String(sourceText[selectedRange]), selection.text)
        XCTAssertEqual(pending.request.inputs.compactMap(\.text).joined(separator: "\n"), selection.text)
        XCTAssertEqual(editor.value as? String, selection.text)
        XCTAssertEqual(document.draftNote, "")

        let returnedText = "MiniApps reader note שלום " + UUID().uuidString
        editor.tap()
        editor.typeKey("a", modifierFlags: .command)
        editor.typeText(returnedText)
        XCTAssertEqual(editor.value as? String, returnedText)
        retainScreenshot(producer, named: "miniapps-reader-quotation-actual-textstudio-result")
        let returnButton = producer.buttons["miniapps.textstudio.return"]
        XCTAssertTrue(returnButton.waitForExistence(timeout: 15) && returnButton.isHittable)
        returnButton.tap()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        XCTAssertTrue(note.waitForExistence(timeout: 30))
        let readerNoteReturned = try await waitUntil(timeout: 30) { note.value as? String == returnedText }
        XCTAssertTrue(readerNoteReturned)
        let readerAcknowledged = try await waitUntil(timeout: 15) {
            (try? self.records(in: shared).first { $0.request.id == pending.request.id }?.acknowledged) == true
        }
        XCTAssertTrue(readerAcknowledged)
        let receipt = try persistedReceipt(requestID: pending.request.id, databasePath: document.profile)
        XCTAssertGreaterThan(receipt.annotationID, 0)
        XCTAssertNotEqual(receipt.annotationID, try XCTUnwrap(original.annotationID))
        XCTAssertEqual(receipt.annotationUUID, document.annotationUUID)
        XCTAssertEqual(receipt.bookID, document.bookID)
        XCTAssertEqual(receipt.contentID, document.contentID)
        XCTAssertEqual(receipt.rangeLocation, document.rangeLocation)
        XCTAssertEqual(receipt.rangeLength, document.rangeLength)
        XCTAssertEqual(receipt.context, document.context)
        XCTAssertEqual(receipt.note, returnedText)
        XCTAssertEqual(receipt.count, 1)
        retainScreenshot(app, named: "otzaria-reader-result-original-linked-note")
        attachReceipt(receipt, requestID: pending.request.id, name: "miniapps-reader-original-source-linked-receipt")

        tap(app.buttons["annotation-cancel-toolbar"])
        let readerNoteClosed = try await waitUntil(timeout: 20) { !note.exists }
        XCTAssertTrue(readerNoteClosed)
        assertReaderHasText()
        let renderedAfter = try XCTUnwrap(reader.value as? String)
        XCTAssertTrue(renderedBefore.utf8.elementsEqual(renderedAfter.utf8),
                      "Creating the linked note must preserve the actual displayed source")
        let afterHash = try fileSHA256(corpus)
        XCTAssertEqual(afterHash, beforeHash, "The original corpus database must remain byte-identical")
        let proof: [String: Any] = ["profileID": "miniTest10", "databaseName": corpus.lastPathComponent,
            "beforeSHA256": beforeHash, "afterSHA256": afterHash, "expectedSHA256": expectedHash,
            "readerTextUnchanged": renderedBefore.utf8.elementsEqual(renderedAfter.utf8),
            "requestID": pending.request.id.uuidString, "annotationID": receipt.annotationID]
        let attachment = XCTAttachment(data: try JSONSerialization.data(withJSONObject: proof, options: [.sortedKeys]),
                                      uniformTypeIdentifier: "public.json")
        attachment.name = "miniapps-reader-original-corpus-unchanged"; attachment.lifetime = .keepAlways; add(attachment)
        retainScreenshot(app, named: "otzaria-reader-corpus-unchanged-after-miniapps")
        try await openAnnotations()
        XCTAssertEqual(Set(annotationRows().allElementsBoundByIndex.map(\.identifier)),
                       expectedRows.union(["original-book-annotation-" + String(receipt.annotationID)]))
        tap(app.navigationBars["Annotations"].buttons["Close"])
    }

    @MainActor
    private func nativeSelectionMiniAppsAction() -> XCUIElement? {
        let predicate = NSPredicate(format: "identifier == %@ OR label == %@",
                                    "otzaria-reader-miniapps", "Mini Apps")
        for query in [app.buttons, app.menuItems] {
            if let action = query.matching(predicate).allElementsBoundByIndex.first(where: { $0.exists && $0.isHittable }) {
                return action
            }
        }
        return nil
    }

    @MainActor
    private func openMiniAppsFromNativeReaderSelection(_ reader: XCUIElement) async throws {
        // Real text gestures only: no programmatic selection or callback fixture.
        // The visible page can begin with short headings, so use bounded visible
        // text positions if the first long press lands in paragraph whitespace.
        let positions = [CGVector(dx: 0.78, dy: 0.14), CGVector(dx: 0.52, dy: 0.22),
                         CGVector(dx: 0.66, dy: 0.34)]
        for position in positions {
            XCTAssertTrue(reader.isHittable)
            reader.coordinate(withNormalizedOffset: position).press(forDuration: 1.2)
            let menuReady = try await waitUntil(timeout: 4) {
                self.nativeSelectionMiniAppsAction() != nil
                    || self.app.buttons["Copy"].firstMatch.exists || self.app.menuItems["Copy"].firstMatch.exists
            }
            if menuReady {
                for _ in 0..<3 {
                    if let action = nativeSelectionMiniAppsAction() {
                        retainScreenshot(app, named: "otzaria-reader-native-selection-miniapps-action")
                        tap(action)
                        return
                    }
                    let predicate = NSPredicate(format: "label IN %@ AND NOT (identifier BEGINSWITH %@)",
                        NSArray(array: ["More", "Show More", "Show more items", "More Actions", "Next"]), "reader-")
                    let candidates = app.menuItems.matching(predicate).allElementsBoundByIndex
                        + app.buttons.matching(predicate).allElementsBoundByIndex
                    guard let more = candidates.first(where: { $0.exists && $0.isHittable }) else { break }
                    tap(more)
                    _ = try await waitUntil(timeout: 3) { self.nativeSelectionMiniAppsAction() != nil }
                }
            }
            reader.tap()
        }
        retainScreenshot(app, named: "otzaria-reader-native-selection-menu-failure")
        let tree = XCTAttachment(string: app.debugDescription)
        tree.name = "otzaria-reader-selection-actual-accessibility-tree"; tree.lifetime = .keepAlways; add(tree)
        throw error("The actual original reader selection menu did not expose Mini Apps")
    }

    private func sourceCorpusDatabase() throws -> URL {
        let root = URL(fileURLWithPath: try XCTUnwrap(
            ProcessInfo.processInfo.environment["MINIAPPS_NATIVE_CORPUS_GROUP"]))
        let files = try XCTUnwrap(FileManager.default.enumerator(at: root,
            includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])).allObjects.compactMap { $0 as? URL }
        let candidates = files.filter { url in
            guard url.lastPathComponent == "seforim.db",
                  let data = try? Data(contentsOf: url.deletingLastPathComponent()
                    .appendingPathComponent("seforim-installation.json")),
                  let manifest = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return false }
            return (manifest["profileID"] as? String ?? manifest["effectiveProfileID"] as? String) == "miniTest10"
        }
        XCTAssertEqual(candidates.count, 1, "Use exactly the installed original miniTest10 corpus")
        return try XCTUnwrap(candidates.first)
    }

    private func fileSHA256(_ url: URL) throws -> String {
        SHA256.hash(data: try Data(contentsOf: url, options: [.mappedIfSafe]))
            .map { String(format: "%02x", $0) }.joined()
    }

    /// XCTest may evaluate NSPredicate blocks off the main executor. Keep
    /// captured UI state and file observations on the test's explicit actor.
    @MainActor
    private func waitUntil(timeout: TimeInterval, condition: @escaping @MainActor () throws -> Bool) async throws -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        repeat {
            if try condition() { return true }
            try await Task.sleep(for: .milliseconds(100))
        } while Date() < deadline
        return false
    }

    @MainActor
    private func annotationRows() -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND NOT (identifier BEGINSWITH %@)",
            "original-book-annotation-", "original-book-annotation-edit-"))
    }

    @MainActor
    private func openAnnotations() async throws {
        tap(app.buttons["reader-more-menu"])
        // The original iPad tab bar also exposes Annotations. Select only
        // the reader's native Menu popover, using the same cell scope as the
        // original study-group menu acceptance helper.
        let action = app.collectionViews.cells.buttons.matching(
            NSPredicate(format: "label == %@", "Annotations")
        )
        XCTAssertTrue(action.firstMatch.waitForExistence(timeout: 15))
        retainScreenshot(app, named: "miniapps-original-reader-annotations-menu")
        let menuTree = XCTAttachment(string: app.debugDescription)
        menuTree.name = "miniapps-original-reader-annotations-menu-ax"
        menuTree.lifetime = .keepAlways
        add(menuTree)
        XCTAssertEqual(action.count, 1, "Require the unique Annotations action in the original reader popup")
        let menuAction = try XCTUnwrap(action.count == 1 ? action.allElementsBoundByIndex.first : nil)
        XCTAssertTrue(menuAction.isHittable)
        menuAction.tap()
        let navigation = app.navigationBars["Annotations"]
        let appeared = navigation.waitForExistence(timeout: 15)
        if !appeared {
            retainScreenshot(app, named: "miniapps-reader-annotations-after-original-menu-action")
            let afterTap = XCTAttachment(string: app.debugDescription)
            afterTap.name = "miniapps-reader-annotations-after-original-menu-action-ax"
            afterTap.lifetime = .keepAlways
            add(afterTap)
        }
        XCTAssertTrue(appeared)
        _ = try XCTUnwrap(appeared ? navigation : nil)
        let list = app.descendants(matching: .any)["original-book-annotations-list"]
        XCTAssertTrue(list.waitForExistence(timeout: 15))
        let loaded = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "loaded"), object: list)
        let loadedOutcome = await XCTWaiter.fulfillment(of: [loaded], timeout: 15)
        XCTAssertEqual(loadedOutcome, .completed)
    }

    @MainActor
    private func editAnnotation(_ row: XCUIElement) {
        XCTAssertTrue(row.isHittable)
        let id = String(row.identifier.dropFirst("original-book-annotation-".count))
        XCTAssertNotNil(Int64(id))
        row.press(forDuration: 1)
        tap(app.buttons["original-book-annotation-edit-" + id])
    }

    private func records(in root: URL) throws -> [Record] {
        let directory = root.appendingPathComponent("requests", isDirectory: true)
        guard FileManager.default.fileExists(atPath: directory.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }.map { try JSONDecoder().decode(Record.self, from: Data(contentsOf: $0)) }
            .filter { $0.request.source.appID == "com.davidpovarsky.chavrusatext" }
    }

    private func persistedReceipt(requestID: UUID, databasePath: String) throws -> Receipt {
        var db: OpaquePointer?
        guard sqlite3_open_v2(databasePath, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK,
              let db else { throw error("Cannot read original annotation database") }
        defer { sqlite3_close(db) }
        var statement: OpaquePointer?
        let sql = """
            SELECT r.annotation_id, a.ckRecordId, a.note, r.result_json,
                   (SELECT COUNT(*) FROM miniapps_result_receipts WHERE request_id = ?),
                   a.bkId, a.contentId, a.startIndex, a.length, a.context
            FROM miniapps_result_receipts r JOIN annotations a ON a.id = r.annotation_id
            WHERE r.request_id = ? AND r.annotation_uuid = a.ckRecordId;
            """
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw error("Original durable receipt table/query is unavailable")
        }
        defer { sqlite3_finalize(statement) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        sqlite3_bind_text(statement, 1, requestID.uuidString, -1, transient)
        sqlite3_bind_text(statement, 2, requestID.uuidString, -1, transient)
        guard sqlite3_step(statement) == SQLITE_ROW else { throw error("Acknowledged result has no original saved row") }
        func string(_ column: Int32) -> String {
            sqlite3_column_text(statement, column).map { String(cString: $0) } ?? ""
        }
        return Receipt(annotationID: sqlite3_column_int64(statement, 0), annotationUUID: string(1),
                       note: string(2), resultJSON: string(3), count: sqlite3_column_int64(statement, 4),
                       bookID: Int(sqlite3_column_int64(statement, 5)), contentID: Int(sqlite3_column_int64(statement, 6)),
                       rangeLocation: Int(sqlite3_column_int64(statement, 7)),
                       rangeLength: Int(sqlite3_column_int64(statement, 8)), context: string(9))
    }

    private func attachReceipt(_ receipt: Receipt, requestID: UUID, name: String) {
        let value: [String: Any] = ["requestID": requestID.uuidString, "annotationID": receipt.annotationID,
            "annotationUUID": receipt.annotationUUID, "note": receipt.note, "receiptCount": receipt.count,
            "savedResultJSON": receipt.resultJSON, "bookID": receipt.bookID, "contentID": receipt.contentID,
            "rangeLocation": receipt.rangeLocation, "rangeLength": receipt.rangeLength, "context": receipt.context]
        guard let data = try? JSONSerialization.data(withJSONObject: value, options: [.sortedKeys]) else {
            XCTFail("Actual receipt attachment is invalid"); return
        }
        let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.json")
        attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }

    @MainActor
    private func retainImageOriginProcess(_ application: XCUIApplication, bundle: String, phase: String) {
        let description = application.debugDescription
        guard let range = description.range(of: #"pid:\s*[0-9]+"#, options: .regularExpression),
              let pid = Int(description[range].dropFirst(4).trimmingCharacters(in: .whitespaces)) else {
            XCTFail("The actual application snapshot has no process identity for image-origin evidence")
            return
        }
        let marker = "OTZARIA_MINIAPPS_IMAGE_PID bundle=\(bundle) pid=\(pid) phase=\(phase)"
        print(marker)
        let evidence = XCTAttachment(string: marker)
        evidence.name = "actual-image-origin-process-\(bundle)-\(pid)"
        evidence.lifetime = .keepAlways
        add(evidence)
    }

    @MainActor
    private func retainScreenshot(_ application: XCUIApplication, named name: String) {
        retainImageOriginProcess(application,
            bundle: application === app ? "com.davidpovarsky.chavrusatext" : "com.itorah.hanlinminiapps",
            phase: name)
        let attachment = XCTAttachment(screenshot: application.screenshot())
        attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }

    private func error(_ message: String) -> NSError {
        NSError(domain: "MiniAppsNativeAcceptance", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
    }
}
