import XCTest

/// Uses the built application's original reader, Settings and annotation sheet.
/// No preference launch override, substitute editor or SDK qualification route.
final class UnifiedAnnotationEditorPreferenceAcceptanceTests: FaithfulReaderUIBase {
    override var readerTestTier: TestTier { .realUI }

    @MainActor
    func testHebrewEditorPreferencesRemainInsideNativeSettings() async throws {
        try launchOrdinaryReader(language: "he")
        try openOriginalSettings()
        let picker = app.buttons["annotation-editor-default"]
        XCTAssertTrue(picker.isHittable)
        XCTAssertTrue(app.windows.firstMatch.frame.contains(picker.frame))
        XCTAssertTrue(picker.label.contains("עורך ברירת המחדל להערות")
                      || picker.staticTexts["עורך ברירת המחדל להערות"].exists,
                      "The actual Settings picker must expose its Hebrew label")
        let disclosure = app.buttons["עורך לפי סוג מסמך"]
        try reveal(disclosure)
        XCTAssertTrue(app.windows.firstMatch.frame.contains(disclosure.frame))
        tap(disclosure)
        let plain = app.buttons["annotation-editor-type-text/plain"]
        try reveal(plain)
        XCTAssertFalse(plain.frame.isEmpty)
        XCTAssertTrue(app.windows.firstMatch.frame.contains(plain.frame))
        // Retained for actual visual inspection; launch locale alone is not an
        // assertion that every RTL/accessibility presentation is correct.
        retainNativeEvidence("unified-editor-hebrew-settings-for-rtl-review")
        closeOriginalSettings()
    }

    @MainActor
    func testNativeEditorDefaultsAndTypePreferencesPersistAfterRelaunch() async throws {
        try launchOrdinaryReader()
        try openOriginalSettings()
        try await selectPreference("annotation-editor-default", title: "Pinkha / Anytype")

        try revealTypePreferences()
        try await selectPreference("annotation-editor-type-text/plain", title: "Otzaria")
        try await selectPreference("annotation-editor-type-text/markdown", title: "Pinkha / Anytype")
        retainNativeEvidence("unified-editor-native-settings-before-cold-launch")
        closeOriginalSettings()

        let arguments = app.launchArguments
        let environment = app.launchEnvironment
        app.terminate()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 15))
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        XCTAssertEqual(app.launchArguments, arguments)
        XCTAssertEqual(app.launchEnvironment, environment)
        assertReaderHasText()

        try openOriginalSettings()
        try await assertNativeSelection("annotation-editor-default", title: "Pinkha / Anytype")
        try revealTypePreferences()
        try await assertNativeSelection("annotation-editor-type-text/plain", title: "Otzaria")
        try await assertNativeSelection("annotation-editor-type-text/markdown", title: "Pinkha / Anytype")
        retainNativeEvidence("unified-editor-native-settings-persisted-after-cold-launch")

        // Restore the ordinary test application's choices using its actual UI.
        // Settings persistence is not a claim that Markdown documents are
        // already classified by the pending Unified Documents SDK adapter.
        try await selectPreference("annotation-editor-type-text/markdown", title: "Use app default")
        try await selectPreference("annotation-editor-type-text/plain", title: "Use app default", towardsBottom: false)
        try await selectPreference("annotation-editor-default", title: "Otzaria", towardsBottom: false)
        closeOriginalSettings()
    }

    @MainActor
    func testUnavailableNotebookChoicePreservesUnsavedOriginalText() async throws {
        try launchOrdinaryReader()
        tap(try originalStudyToolsActionInWindow())
        let tools = app.segmentedControls["torah-inspector-tools"]
        XCTAssertTrue(tools.waitForExistence(timeout: 15))
        tap(tools.buttons["Notes"])
        tap(app.buttons["torah-inspector-add-note"])
        let quick = app.textViews["annotation-note-text"]
        XCTAssertTrue(quick.waitForExistence(timeout: 15))
        let draft = "טיוטה שלא נשמרה — Original draft " + UUID().uuidString
        tap(quick)
        quick.typeText(draft)
        XCTAssertEqual(quick.value as? String, draft)

        let chooser = app.buttons["annotation-editor-choice"]
        XCTAssertTrue(chooser.waitForExistence(timeout: 15))
        XCTAssertTrue(chooser.isEnabled)
        tap(chooser)
        let notebook = app.buttons["annotation-editor-option-notebook"]
        XCTAssertTrue(notebook.waitForExistence(timeout: 15))
        XCTAssertFalse(notebook.isEnabled,
                       "An unregistered original Notebook SDK must not expose a substitute editor")
        let pinkha = app.buttons["annotation-editor-option-pinkha"]
        XCTAssertTrue(pinkha.exists)
        XCTAssertFalse(pinkha.isEnabled, "The original saved-note guard still applies")
        retainNativeEvidence("unified-editor-unavailable-options-preserve-unsaved-draft")

        let local = app.buttons["annotation-editor-option-local"]
        XCTAssertTrue(local.exists && local.isEnabled)
        tap(local)
        try await waitForChoiceToClose(notebook)
        XCTAssertEqual(quick.value as? String, draft)
        XCTAssertFalse(app.descendants(matching: .any)["annotation-expanded-editor-host"].exists)
        XCTAssertTrue(app.buttons["annotation-save-toolbar"].isEnabled)
        let continuation = " המשך"
        tap(quick)
        quick.typeText(continuation)
        let edited = try XCTUnwrap(quick.value as? String)
        XCTAssertTrue(edited.contains(continuation))
        XCTAssertEqual(edited.replacingOccurrences(of: continuation, with: ""), draft,
                       "The original bytes survive even when an RTL caret inserts inside the line")
        retainNativeEvidence("unified-editor-original-draft-remains-editable")
        tap(app.buttons["annotation-cancel-toolbar"])
        try await waitForChoiceToClose(quick)
        tap(app.buttons["torah-inspector-close"])
        assertReaderHasText()
    }

    @MainActor
    private func launchOrdinaryReader(language: String = "en") throws {
        for key in ["OTZARIA_ORIGINAL_EDITOR_QUALIFICATION", "OTZARIA_ORIGINAL_EDITOR_PROCESS_RESUME"] {
            XCTAssertNil(ProcessInfo.processInfo.environment[key])
        }
        XCTAssertTrue(isPad, "This focused entry journey uses the original iPad study inspector")
        XCUIDevice.shared.orientation = .landscapeLeft
        launchReader(scenario: "readerDetail", backend: "otzaria", language: language)
        XCTAssertFalse(app.launchArguments.contains("-smokeBypassBootstrap"))
        XCTAssertFalse(app.launchArguments.contains("-otzaria.annotationEditor.preferences.v1"))
        XCTAssertNil(app.launchEnvironment["OTZARIA_ORIGINAL_EDITOR_QUALIFICATION"])
        XCTAssertNil(app.launchEnvironment["OTZARIA_ORIGINAL_EDITOR_PROCESS_RESUME"])
        XCTAssertNil(app.launchEnvironment["OTZARIA_ANNOTATION_ACCEPTANCE_DATABASE"])
        assertReaderHasText()
    }

    @MainActor
    private func openOriginalSettings() throws {
        let settings = app.buttons["main-settings-button"]
        if !settings.exists || !settings.isHittable {
            let library = app.buttons["reader-sidebar-page-0"]
            if !library.exists || !library.isHittable { tap(readerSidebarToggle()) }
            tap(library)
        }
        XCTAssertTrue(settings.waitForExistence(timeout: 15))
        XCTAssertTrue(settings.isHittable)
        tap(settings)
        XCTAssertTrue(app.buttons["settings-done-button"].waitForExistence(timeout: 15))
        try reveal(app.buttons["annotation-editor-default"])
    }

    @MainActor
    private func closeOriginalSettings() {
        tap(app.buttons["settings-done-button"])
        assertReaderHasText()
    }

    @MainActor
    private func revealTypePreferences() throws {
        let plain = app.buttons["annotation-editor-type-text/plain"]
        if !plain.exists {
            let disclosure = app.buttons["Editor by document type"]
            try reveal(disclosure)
            tap(disclosure)
        }
        try reveal(plain)
    }

    @MainActor
    private func reveal(_ element: XCUIElement, towardsBottom: Bool = true) throws {
        for _ in 0..<8 {
            if element.exists && element.isHittable { break }
            if towardsBottom { app.swipeUp() } else { app.swipeDown() }
        }
        XCTAssertTrue(element.exists && element.isHittable,
                      "The actual original Settings control must be visible")
    }

    @MainActor
    private func selectPreference(_ identifier: String, title: String,
                                  towardsBottom: Bool = true) async throws {
        let picker = app.buttons[identifier]
        try reveal(picker, towardsBottom: towardsBottom)
        tap(picker)
        let choices = app.buttons.matching(NSPredicate(format: "label == %@", title))
        XCTAssertTrue(choices.firstMatch.waitForExistence(timeout: 15))
        XCTAssertEqual(choices.count, 1, "Select one real native picker option")
        XCTAssertTrue(choices.firstMatch.isEnabled)
        tap(choices.firstMatch)
        try await assertNativeSelection(identifier, title: title)
    }

    @MainActor
    private func assertNativeSelection(_ identifier: String, title: String) async throws {
        let picker = app.buttons[identifier]
        try reveal(picker)
        let settled = await XCTWaiter.fulfillment(of: [XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in
                picker.value as? String == title
                    || picker.staticTexts.matching(NSPredicate(format: "label == %@", title)).count == 1
            }, object: nil
        )], timeout: 15)
        XCTAssertEqual(settled, .completed, "The current native picker must expose the saved choice")
    }

    @MainActor
    private func waitForChoiceToClose(_ element: XCUIElement) async throws {
        let result = await XCTWaiter.fulfillment(of: [XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"), object: element
        )], timeout: 20)
        XCTAssertEqual(result, .completed)
    }
}
