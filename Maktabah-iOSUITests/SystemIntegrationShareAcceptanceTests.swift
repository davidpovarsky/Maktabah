import Foundation
import XCTest

/// These methods enter the genuine installed extensions through Safari's
/// native activity sheet. They never instantiate a host/controller themselves.
class SystemIntegrationShareAcceptanceTests: SystemIntegrationRuntimeBase {
    @MainActor
    func testActionCopiesOriginalSourceBackToSafariWithoutOpeningApp() async throws {
        let input = try prepareRuntime()
        let host = try await openForeignHost(input)
        try openShareSurface(.action)
        let sharedQuery = try element("system-share-query")
        let receivedText = try XCTUnwrap(sharedQuery.value as? String)
        XCTAssertTrue(receivedText.utf8.elementsEqual(
            host.note.trimmingCharacters(in: .whitespacesAndNewlines).utf8),
            "Action must receive the actual Safari selection before its query is replaced.")
        _ = try openOriginalSource(input)
        try element("system-share-use-source").tap()
        try waitUntil("Action extension finishes to foreign host") {
            !self.safari.descendants(matching: .any)["system-share-root"].exists
        }
        requireHostTerminated("Action completion")
        let output = safari.textViews[try label("foreignReturned")]
        XCTAssertTrue(output.waitForExistence(timeout: 10)); output.tap()
        output.typeKey("v", modifierFlags: .command)
        // Only an explicit Copy Source action authorizes this clipboard export.
        // Safari pastes it through the system; the test does not read UIPasteboard.
        try waitUntil("Source reaches a different app") {
            ((output.value as? String) ?? "").contains(input.source.text)
        }
        let actual = try XCTUnwrap(output.value as? String)
        XCTAssertGreaterThanOrEqual(actual.utf8.count, input.source.text.utf8.count)
        let attachment = XCTAttachment(string: actual); attachment.name = "actual-source-pasted-in-safari"
        attachment.lifetime = .keepAlways; add(attachment)
        requireHostTerminated("foreign host consumes source")
        captureSystemState("action-returned-original-source")
    }

    @MainActor
    func testShareSavesOriginalNoteAndTagsThenOriginalAppDisplaysSameRow() async throws {
        let input = try prepareRuntime(), store = SystemIntegrationOriginalStore(input: input)
        let before = try store.counts()
        let host = try await openForeignHost(input)
        XCTAssertNil(try store.note(exactText: host.expectedSharedNote))
        try openShareSurface(.save)
        _ = try openOriginalSource(input)
        try element("system-share-add-note").tap()
        let editor = try element("annotation-note-text", timeout: 40)
        XCTAssertTrue(((editor.value as? String) ?? "").utf8.elementsEqual(host.expectedSharedNote.utf8),
            "Safari preprocessing must preserve authored Unicode note bytes.")
        let tags = ["system-" + host.token, "עברית", "عربي"]
        let tagField = safari.textFields[try label("tagPlaceholder")]
        XCTAssertTrue(tagField.waitForExistence(timeout: 10))
        replaceText(tagField, with: tags.joined(separator: ", "))
        try element("annotation-save-toolbar").tap()
        let row = try waitForSavedNote(host.expectedSharedNote, store: store)
        XCTAssertEqual(Set(row.tags), Set(tags))
        store.assertSelection(row, witness: nil)
        let after = try store.counts()
        XCTAssertEqual(after.annotations, before.annotations + 1)
        XCTAssertEqual(after.receipts, before.receipts + 1)
        try waitUntil("Committed Share closes to Safari") {
            !self.safari.descendants(matching: .any)["system-share-save-root"].exists
        }
        requireHostTerminated("Share saved before opening original app")
        attach(row, name: "actual-share-original-note-row")
        try verifyOriginalAppNote(row, input: input)
    }

    @MainActor
    func testShareCancelOriginalEditorDoesNotWriteOrDismissForeignHost() async throws {
        let input = try prepareRuntime(), store = SystemIntegrationOriginalStore(input: input)
        let before = try store.counts(), host = try await openForeignHost(input)
        try openShareSurface(.save)
        _ = try openOriginalSource(input)
        try element("system-share-add-note").tap()
        _ = try element("annotation-note-text", timeout: 40)
        try element("annotation-cancel-toolbar").tap()
        _ = try element("system-share-add-note")
        XCTAssertNil(try store.note(exactText: host.expectedSharedNote))
        XCTAssertEqual(try store.counts(), before)
        // Cancel the extension itself after cancelling only the original sheet.
        let back = safari.navigationBars.buttons.matching(NSPredicate(format: "label IN %@",
            [try label("back", system: true), try label("saveTitle"), try label("title")]))
        if !safari.buttons["system-share-cancel"].isHittable {
            let visible = back.allElementsBoundByIndex.filter { $0.isHittable }
            XCTAssertEqual(visible.count, 1); try XCTUnwrap(visible.first).tap()
        }
        try element("system-share-cancel").tap()
        XCTAssertTrue(safari.buttons[try label("foreignSelect")].waitForExistence(timeout: 15))
        XCTAssertNil(try store.note(exactText: host.expectedSharedNote))
        XCTAssertEqual(try store.counts(), before)
        requireHostTerminated("both cancellation boundaries")
        captureSystemState("cancelled-original-draft-without-persistence")
    }

    @MainActor
    func testShareValidationFailureKeepsOriginalEditorAndRetrySavesOnce() async throws {
        let input = try prepareRuntime(), store = SystemIntegrationOriginalStore(input: input)
        let before = try store.counts(), host = try await openForeignHost(input, oversized: true)
        try openShareSurface(.save)
        _ = try openOriginalSource(input)
        try element("system-share-add-note").tap()
        let editor = try element("annotation-note-text", timeout: 40)
        XCTAssertGreaterThan(((editor.value as? String) ?? "").utf8.count, 65_536)
        try element("annotation-save-toolbar").tap()
        try waitUntil("Exactly one original persisted-write error") {
            self.safari.alerts.allElementsBoundByIndex.filter { $0.isHittable }.count == 1
        }
        XCTAssertNil(try store.note(exactText: host.expectedSharedNote))
        XCTAssertEqual(try store.counts(), before)
        captureSystemState("original-save-rejected-oversized-note")
        let alert = try XCTUnwrap(safari.alerts.allElementsBoundByIndex.first(where: { $0.isHittable }))
        let close = alert.buttons
        XCTAssertEqual(close.count, 1); close.element(boundBy: 0).tap()
        let retry = "Retry " + host.token + " — שָׁלוֹם / عَرَبِيّ / e\u{301}"
        replaceText(try element("annotation-note-text"), with: retry)
        try element("annotation-save-toolbar").tap()
        let row = try waitForSavedNote(retry, store: store)
        store.assertSelection(row, witness: nil)
        XCTAssertNil(try store.note(exactText: host.expectedSharedNote))
        let after = try store.counts()
        XCTAssertEqual(after.annotations, before.annotations + 1)
        XCTAssertEqual(after.receipts, before.receipts + 1)
        requireHostTerminated("failed save and successful retry")
        attach(row, name: "actual-original-save-retry-row")
    }

    @MainActor
    func testShareRepeatedBidiSelectionPersistsObservedLaterUTF16Occurrence() async throws {
        let input = try prepareRuntime(), store = SystemIntegrationOriginalStore(input: input)
        let host = try await openForeignHost(input)
        try openShareSurface(.save)
        let source = try openOriginalSource(input)
        let (witness, _) = try selectActualSource(source, input: input, requireRepeatedOccurrence: true)
        try element("system-share-add-note").tap()
        _ = try element("annotation-note-text", timeout: 40)
        try element("annotation-save-toolbar").tap()
        let row = try waitForSavedNote(host.expectedSharedNote, store: store)
        store.assertSelection(row, witness: witness)
        requireHostTerminated("bidi repeated selection save")
        attach(row, name: "actual-later-occurrence-original-row")
        try verifyOriginalAppNote(row, input: input)
    }

    @MainActor
    func testShareFavoriteUsesOriginalStoreAndOriginalHistoryCard() async throws {
        let input = try prepareRuntime(), store = SystemIntegrationOriginalStore(input: input)
        XCTAssertFalse(try store.favorite(), "Choose an un-favorited source in the isolated acceptance installation.")
        _ = try await openForeignHost(input)
        try openShareSurface(.save)
        _ = try openOriginalSource(input)
        try element("system-share-source-actions").tap()
        try element("system-share-add-favorite").tap()
        try waitUntil("Original favorite commit") { (try? store.favorite()) == true }
        try waitUntil("Favorite completion dismisses Share") {
            !self.safari.descendants(matching: .any)["system-share-save-root"].exists
        }
        requireHostTerminated("favorite saved")
        app.activate()
        let history = app.tabBars.buttons[try label("historyTab")]
        XCTAssertTrue(history.waitForExistence(timeout: 20)); history.tap()
        XCTAssertTrue(app.navigationBars[try label("historyTitle")].waitForExistence(timeout: 15))
        let cards = app.buttons.matching(NSPredicate(format:
            "identifier BEGINSWITH %@ AND label CONTAINS %@", "native-history-record-history.favorite.", input.source.title))
        try waitUntil("Original canonical favorite appears after extension write") {
            cards.allElementsBoundByIndex.filter { $0.isHittable }.count == 1
        }
        try XCTUnwrap(cards.allElementsBoundByIndex.first(where: { $0.isHittable })).tap()
        let current = app.staticTexts["reader-current-locator"]
        XCTAssertTrue(current.waitForExistence(timeout: 30))
        XCTAssertEqual(current.label, input.source.locator,
            "The original saved card must route the same source-qualified passage.")
        XCTAssertTrue(try store.favorite())
        captureSystemState("original-favorite-card-and-source")
        // Restore the owned fixture through the same public system action.
        // Never edit the original JSON/SQLite owner to make another case pass.
        app.terminate()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 10))
        try await restoreOriginalFavorite(input, favorite: false)
        XCTAssertFalse(try store.favorite())
    }

    @MainActor
    private func waitForSavedNote(_ text: String, store: SystemIntegrationOriginalStore) throws
        -> SystemIntegrationOriginalStore.Note {
        try waitUntil("Original durable note transaction", timeout: 45) {
            (try? store.note(exactText: text)) != nil
        }
        return try XCTUnwrap(store.note(exactText: text))
    }

    private func attach(_ row: SystemIntegrationOriginalStore.Note, name: String) {
        do {
            let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
            let value = XCTAttachment(data: try encoder.encode(row), uniformTypeIdentifier: "public.json")
            value.name = name; value.lifetime = .keepAlways; add(value)
        } catch { XCTFail("Cannot retain original row evidence: \(error)") }
    }
}
