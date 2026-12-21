import XCTest
import CryptoKit
import SQLite3
import UIKit

/// Exercises the ordinary entry and canonical storage. It never activates the
/// SDK qualification account, injects native bodies, or writes SQLite directly.
final class ProductionAnnotationEditorAcceptanceTests: FaithfulReaderUIBase {
    override var readerTestTier: TestTier { .realUI }
    private var pairedProduction: PairedProductionInstallation?

    @MainActor
    func testOrdinaryEditorSavesSameAnnotationDiscardsDraftAndRecoversAfterTermination() async throws {
        for key in ["OTZARIA_ORIGINAL_EDITOR_QUALIFICATION", "OTZARIA_ORIGINAL_EDITOR_PROCESS_RESUME"] {
            XCTAssertNil(ProcessInfo.processInfo.environment[key])
        }
        XCTAssertTrue(isPad)
        XCUIDevice.shared.orientation = .landscapeLeft
        launchReader(scenario: "readerDetail", backend: "otzaria", language: "en", recordViewport: true)
        XCTAssertFalse(app.launchArguments.contains("-smokeBypassBootstrap"))
        XCTAssertNil(app.launchEnvironment["OTZARIA_ORIGINAL_EDITOR_QUALIFICATION"])
        XCTAssertNil(app.launchEnvironment["OTZARIA_ORIGINAL_EDITOR_PROCESS_RESUME"])
        XCTAssertNil(app.launchEnvironment["OTZARIA_ANNOTATION_ACCEPTANCE_DATABASE"])
        assertReaderHasText()
        let initialViewport = try viewport()

        try await openAnnotations()
        let previousRows = Set(annotationRows().allElementsBoundByIndex.map(\.identifier))
        tap(app.navigationBars["Annotations"].buttons["Close"])
        tap(try originalStudyToolsActionInWindow())
        let tools = app.segmentedControls["torah-inspector-tools"]
        XCTAssertTrue(tools.waitForExistence(timeout: 15))
        tap(tools.buttons["Notes"])
        tap(app.buttons["torah-inspector-add-note"])
        let quick = app.textViews["annotation-note-text"]
        XCTAssertTrue(quick.waitForExistence(timeout: 15))
        try await assertOriginalPinkhaChoiceDisabled(
            "A new note must first obtain its real saved UUID")
        XCTAssertFalse(app.buttons["annotation-original-editor-open"].exists)

        let firstText = "Alpha שלום " + UUID().uuidString
        let secondText = "דברי תורה Beta " + UUID().uuidString
        tap(quick)
        quick.typeText(firstText)
        XCTAssertEqual(quick.value as? String, firstText)
        tap(app.buttons["annotation-save-toolbar"])
        try await waitForAbsence(quick)
        tap(app.buttons["torah-inspector-close"])
        try await openAnnotations()
        let row = try await newAnnotationRow(previous: previousRows)
        let rowIdentifier = row.identifier
        let rowID = try XCTUnwrap(Int64(rowIdentifier.dropFirst("original-book-annotation-".count)))
        try editAnnotation(row)
        XCTAssertTrue(quick.waitForExistence(timeout: 15))
        XCTAssertEqual(quick.value as? String, firstText)
        try await assertOriginalPinkhaChoiceEnabled()
        let originalPlain = try readCanonicalRow(rowID)
        XCTAssertEqual(originalPlain.preview, firstText)
        XCTAssertNil(originalPlain.body)
        attachStorage(originalPlain, stage: "saved-plain-row")

        // Clearing uses actual native selection and keyboard deletion. Empty
        // text is a real edit, not permission to restore a global cached draft.
        tap(quick)
        quick.typeKey("a", modifierFlags: .command)
        quick.typeText(XCUIKeyboardKey.delete.rawValue)
        XCTAssertEqual(quick.value as? String, "")
        tap(app.buttons["annotation-save-toolbar"])
        try await waitForAbsence(quick)
        let cleared = try readCanonicalRow(rowID)
        XCTAssertEqual(cleared.id, originalPlain.id)
        XCTAssertEqual(cleared.uuid, originalPlain.uuid)
        XCTAssertEqual(cleared.preview, "")
        XCTAssertNil(cleared.body)
        attachStorage(cleared, stage: "native-clear-kept-same-uuid")
        try editAnnotation(row)
        XCTAssertTrue(quick.waitForExistence(timeout: 15))
        try await assertOriginalPinkhaChoiceEnabled()
        XCTAssertEqual(quick.value as? String, "")
        tap(quick)
        quick.typeText(firstText)
        tap(app.buttons["annotation-save-toolbar"])
        try await waitForAbsence(quick)
        try editAnnotation(row)
        try await assertOriginalPinkhaChoiceEnabled()
        let before = try readCanonicalRow(rowID)
        XCTAssertEqual(before.id, originalPlain.id)
        XCTAssertEqual(before.uuid, originalPlain.uuid)
        XCTAssertEqual(before.preview, firstText)
        XCTAssertNil(before.body)

        // Real unsaved quick input must block expansion, and Cancel must leave
        // the canonical row unchanged. No helper resets the body for the test.
        tap(quick)
        quick.typeText(" pending")
        try await assertOriginalPinkhaChoiceDisabled(
            "An unsaved quick-editor draft must block the actual Pinkha option")
        XCTAssertEqual(quick.value as? String, firstText + " pending")
        tap(app.buttons["annotation-cancel-toolbar"])
        XCTAssertTrue(row.waitForExistence(timeout: 15))
        XCTAssertEqual(try readCanonicalRow(rowID), before)
        try editAnnotation(row)
        // Keep this choice once, then verify its automatic next opening below.
        try await openExpandedEditorFromPicker(resetForNextOpening: false)
        let host = try await expandedHost()
        let first = try await uniqueBody(firstText, in: host)
        // The known single-line body is selected through the actual UITextView.
        // The original Return delegate creates the second native block.
        first.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)).tap()
        first.typeText("\n")
        let secondBlank = try await blankBody(after: firstText, in: host)
        tap(secondBlank)
        secondBlank.typeText(secondText)
        try await assertTwoBodies(firstText, secondText, in: host)
        retainNativeEvidence("normal-editor-two-original-blocks")
        tap(app.buttons["annotation-expanded-editor-save"])
        XCTAssertTrue(app.staticTexts["Note saved"].waitForExistence(timeout: 120))
        XCTAssertFalse(app.buttons["annotation-expanded-editor-save"].exists)
        let saved = try readCanonicalRow(rowID)
        XCTAssertEqual(saved.id, before.id)
        XCTAssertEqual(saved.uuid, before.uuid)
        XCTAssertEqual(saved.revision, before.revision + 1)
        XCTAssertNotNil(saved.body)
        XCTAssertGreaterThan(saved.body?.count ?? 0, 16)
        XCTAssertTrue(saved.preview.contains(firstText) && saved.preview.contains(secondText))
        XCTAssertNotEqual(saved.payloadDigest, before.payloadDigest)
        attachStorage(saved, stage: "native-body-saved-same-uuid")
        tap(app.buttons["annotation-expanded-editor-close"])
        try await waitForAbsence(quick)
        XCTAssertTrue(row.waitForExistence(timeout: 15))

        // Opening normally must restore the actual complete body. The legacy
        // quick Save stays disabled so its secondary preview cannot replace it.
        try editAnnotation(row)
        let automaticallyReopened = try await expandedHost()
        try await assertTwoBodies(firstText, secondText, in: automaticallyReopened)
        XCTAssertFalse(app.buttons["annotation-expanded-editor-open"].exists)
        try await resetExpandedPreferenceForNextOpening()
        XCTAssertEqual(try readCanonicalRow(rowID), saved,
                       "Changing the next-opening preference cannot save or migrate the live note")
        tap(app.buttons["annotation-expanded-editor-close"])
        tap(app.buttons["Discard draft"])
        try await waitForAbsence(quick)
        try editAnnotation(row)
        XCTAssertTrue(quick.waitForExistence(timeout: 15))
        XCTAssertFalse(app.buttons["annotation-save-toolbar"].isEnabled)
        try await openExpandedEditorFromPicker(resetForNextOpening: false)
        let reopened = try await expandedHost()
        try await assertTwoBodies(firstText, secondText, in: reopened)
        let discardSuffix = " discarded-" + UUID().uuidString
        let second = try await uniqueBody(secondText, in: reopened)
        second.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)).tap()
        second.typeText(discardSuffix)
        try await requireTypedFragment(discardSuffix, in: reopened)
        try await resetExpandedPreferenceForNextOpening()
        try await requireTypedFragment(discardSuffix, in: reopened)
        XCTAssertEqual(try readCanonicalRow(rowID), saved,
                       "Resetting the next editor must preserve both the private draft and saved bytes")
        retainNativeEvidence("unified-editor-preference-reset-keeps-private-native-draft")
        tap(app.buttons["annotation-expanded-editor-close"])
        tap(app.buttons["Discard draft"])
        try await waitForAbsence(quick)
        XCTAssertEqual(try readCanonicalRow(rowID), saved, "Discard never commits the private native draft")
        attachStorage(try readCanonicalRow(rowID), stage: "discard-preserved-canonical-bytes")

        // Terminate with an actual unsaved native edit, without an SDK resume
        // marker or a prepare-for-test hook. Reopening must use saved SQLite.
        try editAnnotation(row)
        try await openExpandedEditorFromPicker()
        let beforeTermination = try await expandedHost()
        try await assertTwoBodies(firstText, secondText, in: beforeTermination)
        let interruptedSuffix = " interrupted-" + UUID().uuidString
        let interrupted = try await uniqueBody(secondText, in: beforeTermination)
        interrupted.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)).tap()
        interrupted.typeText(interruptedSuffix)
        try await requireTypedFragment(interruptedSuffix, in: beforeTermination)
        let arguments = app.launchArguments
        let environment = app.launchEnvironment
        retainNativeEvidence("normal-editor-uncommitted-before-termination")
        app.terminate()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 15))
        XCTAssertEqual(try readCanonicalRow(rowID), saved)
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        XCTAssertEqual(app.launchArguments, arguments)
        XCTAssertEqual(app.launchEnvironment, environment)
        assertReaderHasText()
        let relaunchedViewport = try viewport()
        XCTAssertEqual(relaunchedViewport.source, initialViewport.source)
        XCTAssertEqual(relaunchedViewport.object, initialViewport.object)
        XCTAssertEqual(relaunchedViewport.offset, initialViewport.offset, accuracy: 1)
        try await openAnnotations()
        XCTAssertEqual(Set(annotationRows().allElementsBoundByIndex.map(\.identifier)),
                       previousRows.union([rowIdentifier]))
        let resumedRows = app.buttons.matching(identifier: rowIdentifier)
        XCTAssertEqual(resumedRows.count, 1)
        try editAnnotation(resumedRows.firstMatch)
        XCTAssertTrue(quick.waitForExistence(timeout: 15))
        XCTAssertFalse(app.buttons["annotation-save-toolbar"].isEnabled)
        try await openExpandedEditorFromPicker()
        let relaunched = try await expandedHost()
        try await assertTwoBodies(firstText, secondText, in: relaunched)
        XCTAssertFalse(relaunched.textViews.matching(NSPredicate(
            format: "value CONTAINS %@ OR value CONTAINS %@", discardSuffix, interruptedSuffix
        )).firstMatch.exists)
        XCTAssertEqual(try readCanonicalRow(rowID), saved)
        attachStorage(try readCanonicalRow(rowID), stage: "cold-open-preserved-same-rich-body")
        retainNativeEvidence("normal-editor-cold-open-two-original-blocks")
        tap(app.buttons["annotation-expanded-editor-close"])
        tap(app.buttons["Discard draft"])
        try await waitForAbsence(quick)

        // Opening the real account UI requires an actual native local AccountStop.
        // Cancelling before the explicit send must preserve the saved note, then
        // reopening native editing must recover the SAME private localOnly account.
        try editAnnotation(resumedRows.firstMatch)
        let share = app.buttons["annotation-anytype-share-open"]
        try await waitForEnabled(share)
        tap(share)
        let originalAccount = app.descendants(matching: .any)["annotation-anytype-original-account"]
        XCTAssertTrue(originalAccount.waitForExistence(timeout: 120))
        XCTAssertFalse(app.buttons["annotation-anytype-share-confirm"].exists)
        XCTAssertEqual(try readCanonicalRow(rowID), saved)
        retainNativeEvidence("normal-local-editor-to-original-account-presentation")
        tap(app.buttons["annotation-anytype-share-close"])
        try await waitForAbsence(originalAccount)
        XCTAssertTrue(resumedRows.firstMatch.waitForExistence(timeout: 120))
        XCTAssertEqual(try readCanonicalRow(rowID), saved)
        try editAnnotation(resumedRows.firstMatch)
        try await openExpandedEditorFromPicker()
        let afterAccountClose = try await expandedHost()
        try await assertTwoBodies(firstText, secondText, in: afterAccountClose)
        XCTAssertEqual(try readCanonicalRow(rowID), saved)
        retainNativeEvidence("normal-original-account-close-to-local-editor")
        tap(app.buttons["annotation-expanded-editor-close"])
        tap(app.buttons["Discard draft"])
        try await waitForAbsence(quick)

        // Cancelled Share has no native mapping: no target/body/ACK is invented.
        try editAnnotation(resumedRows.firstMatch)
        let receive = app.buttons["annotation-anytype-receive-open"]
        try await waitForEnabled(receive)
        tap(receive)
        XCTAssertTrue(app.staticTexts["No shared copy in this space"].waitForExistence(timeout: 30))
        XCTAssertFalse(app.buttons["annotation-anytype-receive-read"].exists)
        XCTAssertFalse(app.buttons["annotation-anytype-receive-accept"].exists)
        XCTAssertEqual(try readCanonicalRow(rowID), saved)
        retainNativeEvidence("normal-receive-without-native-mapping-preserves-body")
        tap(app.buttons["annotation-anytype-receive-close"])
        try await waitForAbsence(quick)
        XCTAssertEqual(try readCanonicalRow(rowID), saved)
        tap(app.navigationBars["Annotations"].buttons["Close"])
        let finalViewport = try viewport()
        XCTAssertEqual(finalViewport.source, initialViewport.source)
        XCTAssertEqual(finalViewport.object, initialViewport.object)
        XCTAssertEqual(finalViewport.offset, initialViewport.offset, accuracy: 1)
    }


    /// Actual original Notebook, native chooser and saved plain-note handoff.
    /// Both full-screen callbacks retain the same private draft while hidden.
    /// A real profile switch and return must never revive the former owner.
    @MainActor
    func testOriginalNotebookFullScreenHidesResumesAndRejectsChangedOwner() async throws {
        XCTAssertTrue(isPad)
        for key in ["OTZARIA_ORIGINAL_EDITOR_QUALIFICATION", "OTZARIA_ORIGINAL_EDITOR_PROCESS_RESUME"] {
            XCTAssertNil(ProcessInfo.processInfo.environment[key])
        }
        XCUIDevice.shared.orientation = .landscapeLeft
        launchReader(scenario: "readerDetail", backend: "otzaria", language: "en", recordViewport: true)
        XCTAssertFalse(app.launchArguments.contains("-smokeBypassBootstrap"))
        XCTAssertNil(app.launchEnvironment["OTZARIA_ORIGINAL_EDITOR_QUALIFICATION"])
        XCTAssertNil(app.launchEnvironment["OTZARIA_ANNOTATION_ACCEPTANCE_DATABASE"])
        assertReaderHasText()
        try chooseOriginalQuickEditorDefaultForRetainedJourney()

        // Create through the original management UI before either editor owns
        // a source. No workspace JSON, provider, account or ownership is seeded.
        let sidecar = try workspaceSidecarURL()
        let initial = try FullScreenOwnerWorkspace.read(sidecar)
        let sceneID = try XCTUnwrap(initial.lastActiveSceneID)
        let initialProfileID = try XCTUnwrap(initial.scenes[sceneID]).profileID
        let initialProfile = try XCTUnwrap(initial.profiles.first { $0.id == initialProfileID })
        let otherName = "Full-screen owner " + UUID().uuidString
        tap(app.buttons["study-profile-menu"])
        tap(app.buttons["Manage Study Profiles"])
        tap(app.buttons["study-profile-create"])
        let name = app.textFields["Profile name"]
        XCTAssertTrue(name.waitForExistence(timeout: 15))
        tap(name)
        name.typeText(otherName)
        tap(app.buttons["Save"])
        XCTAssertTrue(app.staticTexts[otherName].waitForExistence(timeout: 15))
        let created = try FullScreenOwnerWorkspace.read(sidecar)
        let others = created.profiles.filter { $0.name == otherName }
        XCTAssertEqual(others.count, 1)
        let other = try XCTUnwrap(others.first)
        XCTAssertNotEqual(other.id, initialProfile.id)
        XCTAssertEqual(created.scenes[sceneID]?.profileID, initialProfile.id)
        tap(app.buttons["Done"])
        assertReaderHasText()

        let host = app.descendants(matching: .any)["annotation-notebook-editor-host"]
        let quick = app.textViews["annotation-note-text"]
        let resume = app.buttons["annotation-editor-resume"]
        let unavailable = app.descendants(matching: .any)["annotation-editor-unavailable-hidden"]
        var observedRows = Set<Int64>()
        for dirty in [false, true] {
            let route = dirty ? "dirty" : "clean"
            try await openAnnotations()
            let previous = Set(annotationRows().allElementsBoundByIndex.map(\.identifier))
            tap(app.navigationBars["Annotations"].buttons["Close"])
            tap(try originalStudyToolsActionInWindow())
            tap(app.segmentedControls["torah-inspector-tools"].buttons["Notes"])
            tap(app.buttons["torah-inspector-add-note"])
            XCTAssertTrue(quick.waitForExistence(timeout: 15))
            let savedText = "Full-screen original " + route + " שלום " + UUID().uuidString
            tap(quick)
            quick.typeText(savedText)
            tap(app.buttons["annotation-save-toolbar"])
            try await waitForAbsence(quick)
            tap(app.buttons["torah-inspector-close"])
            try await openAnnotations()
            let row = try await newAnnotationRow(previous: previous)
            let rowID = try XCTUnwrap(Int64(row.identifier.dropFirst("original-book-annotation-".count)))
            XCTAssertTrue(observedRows.insert(rowID).inserted)
            let canonical = try readCanonicalRow(rowID, expectedBodyFormat: "markdown")
            XCTAssertEqual(canonical.preview, savedText)
            XCTAssertEqual(canonical.revision, 0)
            XCTAssertNil(canonical.payload)
            XCTAssertNil(canonical.body)
            attachFullScreenOwnerStorage(canonical, stage: "fullscreen-" + route + "-saved-plain")
            try editAnnotation(row)
            XCTAssertTrue(quick.waitForExistence(timeout: 15))
            XCTAssertEqual(quick.value as? String, savedText)
            tap(app.buttons["annotation-editor-presentation"])
            let fullScreen = app.buttons.matching(NSPredicate(format: "label == %@", "Full screen"))
            XCTAssertTrue(fullScreen.firstMatch.waitForExistence(timeout: 15))
            XCTAssertEqual(fullScreen.count, 1)
            XCTAssertTrue(fullScreen.firstMatch.isEnabled)
            tap(fullScreen.firstMatch)

            let handedOff = dirty ? savedText + "\nUnsaved original quick draft" : savedText
            if dirty {
                tap(quick)
                quick.typeKey("a", modifierFlags: .command)
                quick.typeText(handedOff)
                XCTAssertEqual(quick.value as? String, handedOff)
                XCTAssertEqual(try readCanonicalRow(rowID, expectedBodyFormat: "markdown"), canonical)
            }
            tap(app.buttons["annotation-editor-choice"])
            let notebook = app.buttons["annotation-editor-option-notebook"]
            try await waitForEnabled(notebook)
            tap(notebook)
            XCTAssertTrue(host.waitForExistence(timeout: 30))
            XCTAssertFalse(app.descendants(matching: .any)["annotation-editor-sidebar"].exists)
            XCTAssertFalse(app.descendants(matching: .any)["annotation-editor-window"].exists)
            XCTAssertFalse(app.descendants(matching: .any)["annotation-expanded-editor-host"].exists)
            let body = try await uniqueBody(handedOff, in: host)
            XCTAssertEqual(try readCanonicalRow(rowID, expectedBodyFormat: "markdown"), canonical)
            if dirty {
                attachFullScreenOwnerStorage(canonical, stage: "fullscreen-dirty-native-handoff")
            }
            let privateDraft = handedOff + "\nPrivate retained draft " + UUID().uuidString
            tap(body)
            body.typeKey("a", modifierFlags: .command)
            body.typeText(privateDraft)
            _ = try await uniqueBody(privateDraft, in: host)
            retainNativeEvidence("fullscreen-" + route + "-actual-draft-before-hide")
            tap(app.buttons["annotation-editor-hide"])
            try await waitForAbsence(host)
            // This closes only the original annotations list, if that parent
            // remains after its own quick-note/full-screen dismissal callback.
            let annotationsClose = app.navigationBars["Annotations"].buttons["Close"]
            if annotationsClose.exists && annotationsClose.isHittable { tap(annotationsClose) }
            XCTAssertTrue(resume.waitForExistence(timeout: 20) && resume.isHittable)
            XCTAssertFalse(unavailable.exists)
            XCTAssertEqual(try readCanonicalRow(rowID, expectedBodyFormat: "markdown"), canonical)
            tap(resume)
            XCTAssertTrue(app.descendants(matching: .any)["annotation-editor-full-screen"].waitForExistence(timeout: 30))
            XCTAssertTrue(host.waitForExistence(timeout: 30))
            _ = try await uniqueBody(privateDraft, in: host)
            XCTAssertEqual(try readCanonicalRow(rowID, expectedBodyFormat: "markdown"), canonical)
            attachFullScreenOwnerStorage(canonical, stage: "fullscreen-" + route + "-same-owner-resumed")
            retainNativeEvidence("fullscreen-" + route + "-same-private-draft-resumed")

            if dirty {
                tap(app.buttons["annotation-editor-hide"])
                try await waitForAbsence(host)
                try await selectFullScreenOwnerProfile(other, sceneID: sceneID, sidecar: sidecar)
                XCTAssertTrue(unavailable.waitForExistence(timeout: 20))
                XCTAssertFalse(resume.exists)
                XCTAssertFalse(host.exists)
                XCTAssertEqual(app.textViews.matching(NSPredicate(format: "value == %@", privateDraft)).count, 0)
                XCTAssertEqual(try readCanonicalRow(rowID, expectedBodyFormat: "markdown"), canonical)
                attachFullScreenOwnerStorage(canonical, stage: "fullscreen-dirty-owner-changed")
                try attachWorkspaceSnapshot("fullscreen-real-other-profile")
                retainNativeEvidence("fullscreen-original-owner-unavailable")
                try await selectFullScreenOwnerProfile(initialProfile, sceneID: sceneID, sidecar: sidecar)
                assertReaderHasText()
                XCTAssertTrue(unavailable.exists)
                XCTAssertFalse(resume.exists, "A real profile ABA cannot revive the former captured owner")
                XCTAssertFalse(host.exists)
                XCTAssertEqual(app.textViews.matching(NSPredicate(format: "value == %@", privateDraft)).count, 0)
                XCTAssertEqual(try readCanonicalRow(rowID, expectedBodyFormat: "markdown"), canonical)
                attachFullScreenOwnerStorage(canonical, stage: "fullscreen-dirty-aba-refused")
                let discardUnavailable = app.buttons["annotation-editor-unavailable-discard"]
                XCTAssertTrue(discardUnavailable.exists && discardUnavailable.isEnabled)
                tap(discardUnavailable)
            } else {
                tap(app.buttons["annotation-notebook-editor-close"])
            }
            let discards = app.buttons.matching(NSPredicate(
                format: "label == %@ AND identifier != %@", "Discard draft", "annotation-editor-unavailable-discard"))
            XCTAssertTrue(discards.firstMatch.waitForExistence(timeout: 15))
            XCTAssertEqual(discards.count, 1)
            XCTAssertTrue(discards.firstMatch.isEnabled)
            tap(discards.firstMatch)
            try await waitForAbsence(host)
            try await waitForAbsence(resume)
            try await waitForAbsence(unavailable)
            XCTAssertEqual(try readCanonicalRow(rowID, expectedBodyFormat: "markdown"), canonical)
            attachFullScreenOwnerStorage(canonical, stage: "fullscreen-" + route + "-discarded")
            retainNativeEvidence("fullscreen-" + route + "-explicit-original-discard")
        }
        XCTAssertEqual(observedRows.count, 2)
        XCTAssertEqual(try FullScreenOwnerWorkspace.read(sidecar).scenes[sceneID]?.profileID, initialProfile.id)
        try attachWorkspaceSnapshot("fullscreen-owner-journey-finished")
        assertReaderHasText()
    }

    private struct FullScreenOwnerWorkspace: Decodable, Sendable {
        struct Profile: Decodable, Sendable { let id: UUID; let name: String }
        struct Scene: Decodable, Sendable { let profileID: UUID; let groupID: UUID }
        let profiles: [Profile]
        let scenes: [String: Scene]
        let lastActiveSceneID: String?
        static func read(_ path: URL) throws -> Self {
            try JSONDecoder().decode(Self.self, from: Data(contentsOf: path))
        }
    }

    @MainActor
    private func selectFullScreenOwnerProfile(_ profile: FullScreenOwnerWorkspace.Profile,
        sceneID: String, sidecar: URL) async throws {
        tap(app.buttons["study-profile-menu"])
        let action = app.buttons.matching(NSPredicate(format: "label == %@", profile.name))
        XCTAssertTrue(action.firstMatch.waitForExistence(timeout: 15))
        XCTAssertEqual(action.count, 1)
        XCTAssertTrue(action.firstMatch.isEnabled)
        tap(action.firstMatch)
        let changed = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            guard let actual = try? FullScreenOwnerWorkspace.read(sidecar) else { return false }
            return actual.lastActiveSceneID == sceneID && actual.scenes[sceneID]?.profileID == profile.id
        }, object: nil)
        let result = await XCTWaiter.fulfillment(of: [changed], timeout: 30)
        XCTAssertEqual(result, .completed)
        let actual = try FullScreenOwnerWorkspace.read(sidecar)
        XCTAssertEqual(actual.lastActiveSceneID, sceneID)
        XCTAssertEqual(actual.scenes[sceneID]?.profileID, profile.id)
    }

    private func attachFullScreenOwnerStorage(_ row: CanonicalRow, stage: String) {
        let value: [String: Any] = [
            "stage": stage, "annotation_id": row.id, "annotation_uuid": row.uuid.uuidString,
            "revision": row.revision, "payload_sha256": row.payloadDigest ?? "",
            "native_body_bytes": row.body?.count ?? 0, "native_body_sha256": row.body.map(Self.sha256) ?? "",
            "source_sha256": row.sourceDigest ?? "", "mutation_id": row.mutationID ?? "",
            "sqlite_open_mode": "read-only", "qualification_mode": false,
            "preview_sha256": Self.sha256(Data(row.preview.utf8))
        ]
        guard let bytes = try? JSONSerialization.data(withJSONObject: value, options: [.sortedKeys]) else {
            XCTFail("Original full-screen storage observation must serialize"); return
        }
        let attachment = XCTAttachment(data: bytes, uniformTypeIdentifier: "public.json")
        attachment.name = stage; attachment.lifetime = .keepAlways; add(attachment)
        print("FULLSCREEN_OWNER_STORAGE " + String(decoding: bytes, as: UTF8.self))
    }


    /// New consumer journey. NotebookKit supplies the actual original editor;
    /// the only SQLite access by this test is the original read-only observer.
    @MainActor
    func testOriginalNotebookSidebarHidesAndResumesTheSamePrivateDraft() async throws {
        try await exerciseRetainedNotebookPresentation(title: "Side panel", container: "annotation-editor-sidebar")
    }

    @MainActor
    func testOriginalNotebookWindowClosesAndResumesTheSamePrivateDraft() async throws {
        try await exerciseRetainedNotebookPresentation(title: "Separate window", container: "annotation-editor-window")
    }

    /// Actual original UI + canonical read-only observer. A hidden editor must
    /// retain the private draft without touching the saved row, UUID or revision.
    @MainActor
    private func exerciseRetainedNotebookPresentation(title: String, container: String) async throws {
        XCTAssertTrue(isPad)
        for key in ["OTZARIA_ORIGINAL_EDITOR_QUALIFICATION", "OTZARIA_ORIGINAL_EDITOR_PROCESS_RESUME"] {
            XCTAssertNil(ProcessInfo.processInfo.environment[key])
        }
        XCUIDevice.shared.orientation = .landscapeLeft
        launchReader(scenario: "readerDetail", backend: "otzaria", language: "en", recordViewport: true)
        XCTAssertFalse(app.launchArguments.contains("-smokeBypassBootstrap"))
        XCTAssertNil(app.launchEnvironment["OTZARIA_ORIGINAL_EDITOR_QUALIFICATION"])
        XCTAssertNil(app.launchEnvironment["OTZARIA_ANNOTATION_ACCEPTANCE_DATABASE"])
        assertReaderHasText()
        try chooseOriginalQuickEditorDefaultForRetainedJourney()
        try await openAnnotations()
        let previous = Set(annotationRows().allElementsBoundByIndex.map(\.identifier))
        tap(app.navigationBars["Annotations"].buttons["Close"])
        tap(try originalStudyToolsActionInWindow())
        tap(app.segmentedControls["torah-inspector-tools"].buttons["Notes"])
        tap(app.buttons["torah-inspector-add-note"])
        let quick = app.textViews["annotation-note-text"]
        XCTAssertTrue(quick.waitForExistence(timeout: 15))
        let original = "Retained original שלום " + UUID().uuidString
        tap(quick)
        quick.typeText(original)
        tap(app.buttons["annotation-save-toolbar"])
        try await waitForAbsence(quick)
        tap(app.buttons["torah-inspector-close"])
        try await openAnnotations()
        let row = try await newAnnotationRow(previous: previous)
        let rowID = try XCTUnwrap(Int64(row.identifier.dropFirst("original-book-annotation-".count)))
        let canonical = try readCanonicalRow(rowID, expectedBodyFormat: "markdown")
        XCTAssertNil(canonical.body)
        try editAnnotation(row)
        XCTAssertTrue(quick.waitForExistence(timeout: 15))
        tap(app.buttons["annotation-editor-presentation"])
        let layout = app.buttons.matching(NSPredicate(format: "label == %@", title)).firstMatch
        XCTAssertTrue(layout.waitForExistence(timeout: 15))
        XCTAssertTrue(layout.isEnabled, "The built iPad app must support the actual selected container")
        tap(layout)
        tap(app.buttons["annotation-editor-choice"])
        let notebook = app.buttons["annotation-editor-option-notebook"]
        try await waitForEnabled(notebook)
        tap(notebook)
        let surface = app.descendants(matching: .any)[container]
        let host = app.descendants(matching: .any)["annotation-notebook-editor-host"]
        XCTAssertTrue(surface.waitForExistence(timeout: 30))
        XCTAssertTrue(host.waitForExistence(timeout: 30))
        XCTAssertFalse(app.descendants(matching: .any)["annotation-expanded-editor-host"].exists)
        if container == "annotation-editor-sidebar" {
            XCTAssertFalse(app.navigationBars["Annotations"].exists,
                           "The original annotations modal must reveal its reader before showing the sidebar")
        }
        let body = try await uniqueBody(original, in: host)
        let draft = original + "\nטיוטה פרטית retained private draft"
        tap(body)
        body.typeKey("a", modifierFlags: .command)
        body.typeText(draft)
        try await requireTypedFragment("retained private draft", in: host)
        XCTAssertEqual(try readCanonicalRow(rowID, expectedBodyFormat: "markdown"), canonical)
        retainNativeEvidence(container + "-private-draft-before-hide")
        tap(app.buttons["annotation-editor-hide"])
        try await waitForAbsence(host)
        let resume = app.buttons["annotation-editor-resume"]
        XCTAssertTrue(resume.waitForExistence(timeout: 20))
        XCTAssertTrue(resume.isHittable)
        XCTAssertEqual(try readCanonicalRow(rowID, expectedBodyFormat: "markdown"), canonical)
        tap(resume)
        XCTAssertTrue(surface.waitForExistence(timeout: 30))
        XCTAssertTrue(host.waitForExistence(timeout: 30))
        _ = try await uniqueBody(draft, in: host)
        XCTAssertEqual(try readCanonicalRow(rowID, expectedBodyFormat: "markdown"), canonical)
        retainNativeEvidence(container + "-same-private-draft-after-resume")

        XCUIDevice.shared.orientation = .portrait
        try await requireTypedFragment("retained private draft", in: host)
        XCUIDevice.shared.orientation = .landscapeLeft
        _ = try await uniqueBody(draft, in: host)
        retainNativeEvidence(container + "-resized-original-editor")
        tap(app.buttons["annotation-notebook-editor-close"])
        let discard = app.buttons["Discard draft"]
        XCTAssertTrue(discard.waitForExistence(timeout: 15))
        tap(discard)
        try await waitForAbsence(host)
        try await waitForAbsence(resume)
        XCTAssertEqual(try readCanonicalRow(rowID, expectedBodyFormat: "markdown"), canonical,
                       "Explicit discard leaves the original canonical row and revision unchanged")
        attachStorage(canonical, stage: container + "-canonical-row-unchanged")
        assertReaderHasText()
    }

    @MainActor
    private func chooseOriginalQuickEditorDefaultForRetainedJourney() throws {
        let settings = app.buttons["main-settings-button"]
        if !settings.exists || !settings.isHittable {
            let library = app.buttons["reader-sidebar-page-0"]
            if !library.exists || !library.isHittable { tap(readerSidebarToggle()) }
            tap(library)
        }
        XCTAssertTrue(settings.waitForExistence(timeout: 15))
        tap(settings)
        let advanced = app.buttons["settings-advanced"]
        for _ in 0..<8 where !(advanced.exists && advanced.isHittable) { app.swipeUp() }
        tap(advanced)
        let picker = app.buttons["annotation-editor-default"]
        for _ in 0..<8 {
            if picker.exists && picker.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(picker.exists && picker.isHittable)
        tap(picker)
        let local = app.buttons.matching(NSPredicate(format: "label == %@", "Otzaria")).firstMatch
        XCTAssertTrue(local.waitForExistence(timeout: 15))
        tap(local)
        tap(app.buttons["settings-done-button"])
        assertReaderHasText()
    }


    @MainActor
    func testOrdinaryNotebookEditorSavesExactSourceAndReopensSameAnnotation() async throws {
        for key in ["OTZARIA_ORIGINAL_EDITOR_QUALIFICATION", "OTZARIA_ORIGINAL_EDITOR_PROCESS_RESUME"] {
            XCTAssertNil(ProcessInfo.processInfo.environment[key])
        }
        XCTAssertTrue(isPad)
        XCUIDevice.shared.orientation = .landscapeLeft
        launchReader(scenario: "readerDetail", backend: "otzaria", language: "en", recordViewport: true)
        XCTAssertFalse(app.launchArguments.contains("-smokeBypassBootstrap"))
        XCTAssertNil(app.launchEnvironment["OTZARIA_ORIGINAL_EDITOR_QUALIFICATION"])
        XCTAssertNil(app.launchEnvironment["OTZARIA_ANNOTATION_ACCEPTANCE_DATABASE"])
        assertReaderHasText()
        let initialViewport = try viewport()
        try await openAnnotations()
        let previous = Set(annotationRows().allElementsBoundByIndex.map(\.identifier))
        tap(app.navigationBars["Annotations"].buttons["Close"])
        tap(try originalStudyToolsActionInWindow())
        tap(app.segmentedControls["torah-inspector-tools"].buttons["Notes"])
        tap(app.buttons["torah-inspector-add-note"])
        let quick = app.textViews["annotation-note-text"]
        XCTAssertTrue(quick.waitForExistence(timeout: 15))
        let original = "Notebook original תורה " + UUID().uuidString
        tap(quick)
        quick.typeText(original)
        tap(app.buttons["annotation-save-toolbar"])
        try await waitForAbsence(quick)
        tap(app.buttons["torah-inspector-close"])
        try await openAnnotations()
        let row = try await newAnnotationRow(previous: previous)
        let identifier = row.identifier
        let rowID = try XCTUnwrap(Int64(identifier.dropFirst("original-book-annotation-".count)))
        let before = try readCanonicalRow(rowID, expectedBodyFormat: "markdown")
        XCTAssertNil(before.body)
        try editAnnotation(row)
        XCTAssertTrue(quick.waitForExistence(timeout: 15))
        tap(app.buttons["annotation-editor-choice"])
        let notebook = app.buttons["annotation-editor-option-notebook"]
        try await waitForEnabled(notebook)
        tap(notebook)
        let host = app.descendants(matching: .any)["annotation-notebook-editor-host"]
        XCTAssertTrue(host.waitForExistence(timeout: 30))
        XCTAssertFalse(app.descendants(matching: .any)["annotation-expanded-editor-host"].exists)
        let source = app.buttons["annotation-notebook-editor-source"]
        XCTAssertTrue(source.waitForExistence(timeout: 15))
        XCTAssertFalse(source.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        tap(source)
        let sourceContext = app.staticTexts["annotation-notebook-editor-source-context"]
        XCTAssertTrue(sourceContext.waitForExistence(timeout: 15))
        XCTAssertFalse(sourceContext.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        retainNativeEvidence("notebook-original-torah-source-display")
        tap(source)
        let body = try await uniqueBody(original, in: host)
        let savedSource = original + "\nSecond original source line שלום"
        tap(body)
        body.typeKey("a", modifierFlags: .command)
        body.typeText(savedSource)
        let save = app.buttons["annotation-notebook-editor-save"]
        try await waitForEnabled(save)
        retainNativeEvidence("notebook-original-editor-consumer-before-canonical-save")
        tap(save)
        let status = app.staticTexts["annotation-notebook-editor-status"]
        let savedStatus = await XCTWaiter.fulfillment(of: [XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == true AND label == %@", "Note saved"), object: status
        )], timeout: 30)
        XCTAssertEqual(savedStatus, .completed)
        let saved = try readCanonicalRow(rowID, expectedBodyFormat: "markdown")
        XCTAssertEqual(saved.id, before.id)
        XCTAssertEqual(saved.uuid, before.uuid)
        XCTAssertEqual(saved.revision, before.revision + 1)
        XCTAssertEqual(saved.body, Data(savedSource.utf8))
        XCTAssertEqual(saved.preview, savedSource)
        attachStorage(saved, stage: "notebook-source-saved-with-original-cas")
        tap(app.buttons["annotation-notebook-editor-close"])
        try await waitForAbsence(quick)
        tap(app.navigationBars["Annotations"].buttons["Close"])

        let arguments = app.launchArguments, environment = app.launchEnvironment
        app.terminate()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 15))
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        XCTAssertEqual(app.launchArguments, arguments)
        XCTAssertEqual(app.launchEnvironment, environment)
        assertReaderHasText()
        try await openAnnotations()
        XCTAssertEqual(Set(annotationRows().allElementsBoundByIndex.map(\.identifier)), previous.union([identifier]))
        try editAnnotation(app.buttons[identifier])
        XCTAssertTrue(host.waitForExistence(timeout: 30), "The saved per-note choice must open original Notebook")
        let reopened = try await uniqueBody(savedSource, in: host)
        XCTAssertEqual(try readCanonicalRow(rowID, expectedBodyFormat: "markdown"), saved)
        let unsaved = savedSource + "\nPrivate draft only"
        tap(reopened)
        reopened.typeKey("a", modifierFlags: .command)
        reopened.typeText(unsaved)
        try await requireTypedFragment("Private draft only", in: host)
        tap(app.buttons["annotation-editor-next-opening"])
        tap(app.buttons["annotation-editor-next-default"])
        XCTAssertTrue(host.exists)
        try await requireTypedFragment("Private draft only", in: host)
        retainNativeEvidence("notebook-original-cold-open-and-preserved-private-draft")
        tap(app.buttons["annotation-notebook-editor-close"])
        tap(app.buttons["Discard draft"])
        try await waitForAbsence(quick)
        XCTAssertEqual(try readCanonicalRow(rowID, expectedBodyFormat: "markdown"), saved)
        tap(app.navigationBars["Annotations"].buttons["Close"])
        let finalViewport = try viewport()
        XCTAssertEqual(finalViewport.source, initialViewport.source)
        XCTAssertEqual(finalViewport.object, initialViewport.object)
        XCTAssertEqual(finalViewport.offset, initialViewport.offset, accuracy: 1)
    }

    @MainActor
    func testOrdinaryPreparationConvertsSavedNoteOnceAndReopensNativeBodyAfterColdLaunch() async throws {
        for key in ["OTZARIA_ORIGINAL_EDITOR_QUALIFICATION", "OTZARIA_ORIGINAL_EDITOR_PROCESS_RESUME"] {
            XCTAssertNil(ProcessInfo.processInfo.environment[key])
        }
        XCTAssertTrue(isPad)
        XCUIDevice.shared.orientation = .landscapeLeft
        launchReader(scenario: "readerDetail", backend: "otzaria", language: "en", recordViewport: true)
        XCTAssertFalse(app.launchArguments.contains("-smokeBypassBootstrap"))
        XCTAssertNil(app.launchEnvironment["OTZARIA_ORIGINAL_EDITOR_QUALIFICATION"])
        XCTAssertNil(app.launchEnvironment["OTZARIA_ORIGINAL_EDITOR_PROCESS_RESUME"])
        XCTAssertNil(app.launchEnvironment["OTZARIA_ANNOTATION_ACCEPTANCE_DATABASE"])
        assertReaderHasText()
        let initial = try viewport()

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
        let savedText = "Backfill שלום תורה " + UUID().uuidString
        tap(quick)
        quick.typeText(savedText)
        XCTAssertEqual(quick.value as? String, savedText)
        tap(app.buttons["annotation-save-toolbar"])
        try await waitForAbsence(quick)
        tap(app.buttons["torah-inspector-close"])
        try await openAnnotations()
        let row = try await newAnnotationRow(previous: previous)
        let identifier = row.identifier
        let rowID = try XCTUnwrap(Int64(identifier.dropFirst("original-book-annotation-".count)))
        let before = try readCanonicalRow(rowID)
        XCTAssertEqual(before.preview, savedText)
        XCTAssertNil(before.body)
        attachStorage(before, stage: "backfill-saved-plain-row")
        tap(app.navigationBars["Annotations"].buttons["Close"])

        try await openOrdinaryNotePreparation()
        let preparation = app.buttons["annotation-backfill-start"]
        let conversion = app.buttons["annotation-native-backfill-start"]
        XCTAssertTrue(preparation.waitForExistence(timeout: 15))
        try revealPreparationControl(conversion)
        XCTAssertTrue(conversion.exists)
        XCTAssertFalse(conversion.isEnabled, "Native conversion requires the original preparation step")
        XCTAssertFalse(app.staticTexts["annotation-native-backfill-workspace-unavailable"].exists)
        XCTAssertEqual(try readCanonicalRow(rowID), before, "Opening Settings must not convert notes")

        try revealPreparationControl(preparation, towardsBottom: false)
        tap(preparation)
        XCTAssertTrue(app.descendants(matching: .any)["annotation-backfill-complete"].waitForExistence(timeout: 120))
        XCTAssertFalse(app.staticTexts["annotation-backfill-error"].exists)
        try revealPreparationControl(conversion)
        try await waitForEnabled(conversion)
        XCTAssertEqual(try readCanonicalRow(rowID), before, "Local planning must not replace a saved body")
        try revealPreparationControl(conversion)
        tap(conversion)
        let confirm = app.buttons["annotation-native-backfill-confirm"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 15))
        try await cancelNativeBackfillConfirmation(confirm)
        XCTAssertEqual(try readCanonicalRow(rowID), before, "Cancelled confirmation must preserve the saved row and envelope")
        attachStorage(try readCanonicalRow(rowID), stage: "backfill-confirmation-cancelled")

        tap(conversion)
        XCTAssertTrue(confirm.waitForExistence(timeout: 15))
        tap(confirm)
        try await waitForBackfillCompletion()
        let saved = try readCanonicalRow(rowID)
        XCTAssertEqual(saved.id, before.id)
        XCTAssertEqual(saved.uuid, before.uuid)
        XCTAssertEqual(saved.revision, before.revision + 1)
        XCTAssertEqual(Data(saved.preview.utf8), Data(savedText.utf8))
        XCTAssertNotNil(saved.body)
        XCTAssertGreaterThan(saved.body?.count ?? 0, 16)
        XCTAssertNotEqual(saved.payloadDigest, before.payloadDigest)
        attachStorage(saved, stage: "backfill-native-body-saved")
        retainNativeEvidence("backfill-original-conversion-and-same-saved-identity")

        // A second actual scan must preserve this committed rich version. It
        // must not issue another local Save or silently downgrade its format.
        try revealPreparationControl(conversion)
        tap(conversion)
        XCTAssertTrue(confirm.waitForExistence(timeout: 15))
        tap(confirm)
        let convertedCount = app.staticTexts["annotation-native-backfill-converted"]
        let repeatedScan = await XCTWaiter.fulfillment(of: [XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == true AND label == %@", "0 notes converted"),
            object: convertedCount
        )], timeout: 30)
        XCTAssertEqual(repeatedScan, .completed)
        try await waitForBackfillCompletion()
        XCTAssertEqual(convertedCount.label, "0 notes converted")
        XCTAssertTrue(app.staticTexts["annotation-native-backfill-rich"].exists)
        XCTAssertEqual(try readCanonicalRow(rowID), saved)
        attachStorage(try readCanonicalRow(rowID), stage: "backfill-repeat-kept-same-version")
        try closeOrdinaryNotePreparation()

        let arguments = app.launchArguments
        let environment = app.launchEnvironment
        app.terminate()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 15))
        XCTAssertEqual(try readCanonicalRow(rowID), saved)
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        XCTAssertEqual(app.launchArguments, arguments)
        XCTAssertEqual(app.launchEnvironment, environment)
        assertReaderHasText()
        let reopenedViewport = try viewport()
        XCTAssertEqual(reopenedViewport.source, initial.source)
        XCTAssertEqual(reopenedViewport.object, initial.object)
        XCTAssertEqual(reopenedViewport.offset, initial.offset, accuracy: 1)
        try await openAnnotations()
        XCTAssertEqual(Set(annotationRows().allElementsBoundByIndex.map(\.identifier)),
                       previous.union([identifier]))
        let resumed = app.buttons.matching(identifier: identifier)
        XCTAssertEqual(resumed.count, 1)
        try editAnnotation(resumed.firstMatch)
        XCTAssertTrue(quick.waitForExistence(timeout: 15))
        XCTAssertFalse(app.buttons["annotation-save-toolbar"].isEnabled)
        try await openExpandedEditorFromPicker()
        let host = try await expandedHost()
        _ = try await uniqueBody(savedText, in: host)
        XCTAssertEqual(try readCanonicalRow(rowID), saved)
        attachStorage(try readCanonicalRow(rowID), stage: "backfill-cold-native-render-kept-body")
        retainNativeEvidence("backfill-cold-open-original-native-body")
        tap(app.buttons["annotation-expanded-editor-close"])
        tap(app.buttons["Discard draft"])
        try await waitForAbsence(quick)
        XCTAssertEqual(try readCanonicalRow(rowID), saved)
        tap(app.navigationBars["Annotations"].buttons["Close"])
    }

    @MainActor
    private func openOrdinaryNotePreparation() async throws {
        let settings = app.buttons["main-settings-button"]
        if !settings.exists || !settings.isHittable {
            let libraryPage = app.buttons["reader-sidebar-page-0"]
            if !libraryPage.exists || !libraryPage.isHittable {
                tap(readerSidebarToggle())
            }
            tap(libraryPage)
        }
        XCTAssertTrue(settings.waitForExistence(timeout: 15))
        XCTAssertTrue(settings.isHittable)
        tap(settings)
        XCTAssertTrue(app.buttons["settings-done-button"].waitForExistence(timeout: 15))
        let advanced = app.buttons["settings-advanced"]
        for _ in 0..<8 where !(advanced.exists && advanced.isHittable) { app.swipeUp() }
        tap(advanced)
        let entry = app.buttons["annotation-backfill-settings"]
        for _ in 0..<8 {
            if entry.exists && entry.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(entry.exists && entry.isHittable)
        tap(entry)
        XCTAssertTrue(app.buttons["annotation-backfill-start"].waitForExistence(timeout: 15))
    }

    @MainActor
    private func revealPreparationControl(_ control: XCUIElement, towardsBottom: Bool = true) throws {
        for _ in 0..<6 {
            if control.exists && control.isHittable { break }
            if towardsBottom { app.swipeUp() } else { app.swipeDown() }
        }
        XCTAssertTrue(control.exists && control.isHittable)
    }

    @MainActor
    private func cancelNativeBackfillConfirmation(_ confirm: XCUIElement) async throws {
        let cancel = app.buttons["annotation-native-backfill-cancel-confirmation"]
        if cancel.exists && cancel.isHittable {
            tap(cancel)
        } else {
            // In a regular iOS size class SwiftUI omits the cancel action and
            // presents this confirmation as a popover. Dismiss the actual
            // presented container by a point proven outside its current frame.
            let windows = app.windows.allElementsBoundByIndex.filter {
                $0.exists && !$0.frame.isEmpty && $0.frame.contains(confirm.frame)
            }
            let window = try XCTUnwrap(windows.min { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height })
            let presentations = app.descendants(matching: .popover)
                .containing(.button, identifier: "annotation-native-backfill-confirm")
                .allElementsBoundByIndex
                + app.sheets.containing(.button, identifier: "annotation-native-backfill-confirm")
                .allElementsBoundByIndex
            let frames = Set(presentations.filter {
                $0.exists && !$0.frame.isEmpty && $0.frame.contains(confirm.frame)
                    && $0.frame.width < window.frame.width - 32
                    && $0.frame.height < window.frame.height - 32
            }.map { NSValue(cgRect: $0.frame) })
            XCTAssertEqual(frames.count, 1, "Require one actual original confirmation popover")
            let popoverFrame = try XCTUnwrap(frames.first).cgRectValue
            let safeBounds = window.frame.insetBy(dx: 32, dy: 32)
            XCTAssertFalse(safeBounds.isEmpty)
            let points = [
                CGPoint(x: safeBounds.minX, y: safeBounds.minY),
                CGPoint(x: safeBounds.maxX, y: safeBounds.minY),
                CGPoint(x: safeBounds.minX, y: safeBounds.maxY),
                CGPoint(x: safeBounds.maxX, y: safeBounds.maxY)
            ]
            let outside = try XCTUnwrap(points.first {
                !popoverFrame.insetBy(dx: -16, dy: -16).contains($0)
            }, "A visible window point must be outside the presented popover")
            XCTAssertFalse(popoverFrame.contains(outside))
            retainNativeEvidence("backfill-original-confirmation-before-outside-dismissal")
            window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(
                dx: outside.x - window.frame.minX, dy: outside.y - window.frame.minY
            )).tap()
        }
        try await waitForAbsence(confirm)
        XCTAssertFalse(confirm.exists)
    }

    @MainActor
    private func waitForBackfillCompletion() async throws {
        let complete = app.descendants(matching: .any)["annotation-native-backfill-complete"]
        XCTAssertTrue(complete.waitForExistence(timeout: 180))
        XCTAssertFalse(app.staticTexts["annotation-native-backfill-failed"].exists)
        XCTAssertFalse(app.staticTexts["annotation-native-backfill-close-failed"].exists)
        XCTAssertTrue(app.staticTexts["annotation-native-backfill-converted"].exists)
    }

    @MainActor
    private func closeOrdinaryNotePreparation() throws {
        let done = app.buttons["settings-done-button"]
        if !done.exists || !done.isHittable {
            let back = app.navigationBars["Prepare existing notes"].buttons["Settings"]
            XCTAssertTrue(back.exists && back.isHittable)
            tap(back)
        }
        XCTAssertTrue(done.waitForExistence(timeout: 15))
        tap(done)
        assertReaderHasText()
    }

    @MainActor
    private func annotationRows() -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND NOT (identifier BEGINSWITH %@)",
            "original-book-annotation-", "original-book-annotation-edit-"))
    }

    @MainActor
    private func openAnnotations() async throws {
        tap(app.buttons["reader-more-menu"])
        let action = app.collectionViews.cells.buttons.matching(NSPredicate(format: "label == %@", "Annotations"))
        XCTAssertTrue(action.firstMatch.waitForExistence(timeout: 15))
        XCTAssertEqual(action.count, 1)
        tap(action.firstMatch)
        XCTAssertTrue(app.navigationBars["Annotations"].waitForExistence(timeout: 15))
        let list = app.descendants(matching: .any)["original-book-annotations-list"]
        XCTAssertTrue(list.waitForExistence(timeout: 15))
        let result = await XCTWaiter.fulfillment(of: [XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == %@", "loaded"), object: list
        )], timeout: 15)
        XCTAssertEqual(result, .completed)
    }

    @MainActor
    private func editAnnotation(_ row: XCUIElement) throws {
        XCTAssertTrue(row.isHittable)
        let rawID = String(row.identifier.dropFirst("original-book-annotation-".count))
        XCTAssertNotNil(Int64(rawID))
        row.press(forDuration: 1)
        tap(app.buttons["original-book-annotation-edit-" + rawID])
    }

    @MainActor
    private func newAnnotationRow(previous: Set<String>) async throws -> XCUIElement {
        let rows = annotationRows()
        let result = await XCTWaiter.fulfillment(of: [XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in
                rows.allElementsBoundByIndex.filter { !previous.contains($0.identifier) }.count == 1
            }, object: nil
        )], timeout: 15)
        XCTAssertEqual(result, .completed)
        let additions = rows.allElementsBoundByIndex.filter { !previous.contains($0.identifier) }
        XCTAssertEqual(additions.count, 1)
        return try XCTUnwrap(additions.first)
    }

    @MainActor
    private func waitForEnabled(_ element: XCUIElement) async throws {
        let result = await XCTWaiter.fulfillment(of: [XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == true AND enabled == true"), object: element
        )], timeout: 20)
        XCTAssertEqual(result, .completed)
    }

    @MainActor
    private func originalPinkhaMenuOption() async throws -> XCUIElement {
        let chooser = app.buttons["annotation-editor-choice"]
        XCTAssertTrue(chooser.waitForExistence(timeout: 15))
        XCTAssertTrue(chooser.isEnabled, "The menu remains available independently of Pinkha")
        tap(chooser)
        let pinkha = app.buttons["annotation-editor-option-pinkha"]
        XCTAssertTrue(pinkha.waitForExistence(timeout: 15))
        return pinkha
    }

    @MainActor
    private func dismissChoiceKeepingOriginalEditor() async throws {
        // These guard checks occur on a plain quick editor. Choosing its real
        // local option dismisses the menu without saving or abandoning a draft.
        let local = app.buttons["annotation-editor-option-local"]
        XCTAssertTrue(local.exists && local.isEnabled)
        tap(local)
        try await waitForAbsence(app.buttons["annotation-editor-option-pinkha"])
        XCTAssertTrue(app.textViews["annotation-note-text"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["annotation-expanded-editor-host"].exists)
    }

    @MainActor
    private func assertOriginalPinkhaChoiceDisabled(_ reason: String) async throws {
        let pinkha = try await originalPinkhaMenuOption()
        XCTAssertFalse(pinkha.isEnabled, reason)
        try await dismissChoiceKeepingOriginalEditor()
    }

    @MainActor
    private func assertOriginalPinkhaChoiceEnabled() async throws {
        let pinkha = try await originalPinkhaMenuOption()
        try await waitForEnabled(pinkha)
        try await dismissChoiceKeepingOriginalEditor()
    }

    @MainActor
    private func openExpandedEditorFromPicker(resetForNextOpening: Bool = true) async throws {
        let pinkha = try await originalPinkhaMenuOption()
        try await waitForEnabled(pinkha)
        tap(pinkha)
        _ = try await expandedHost()
        if resetForNextOpening { try await resetExpandedPreferenceForNextOpening() }
    }

    @MainActor
    private func resetExpandedPreferenceForNextOpening() async throws {
        let host = app.descendants(matching: .any)["annotation-expanded-editor-host"]
        XCTAssertTrue(host.exists)
        tap(app.buttons["annotation-editor-next-opening"])
        let reset = app.buttons["annotation-editor-next-default"]
        XCTAssertTrue(reset.waitForExistence(timeout: 15))
        XCTAssertTrue(reset.isEnabled)
        tap(reset)
        try await waitForAbsence(reset)
        XCTAssertTrue(host.exists, "Preference changes must leave the original native editor mounted")
        XCTAssertTrue(app.buttons["annotation-expanded-editor-save"].isEnabled,
                      "Preference changes must not save or retire a private draft")
    }

    @MainActor
    private func waitForAbsence(_ element: XCUIElement) async throws {
        let result = await XCTWaiter.fulfillment(of: [XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"), object: element
        )], timeout: 20)
        XCTAssertEqual(result, .completed)
    }

    @MainActor
    private func expandedHost() async throws -> XCUIElement {
        let host = app.descendants(matching: .any).matching(identifier: "annotation-expanded-editor-host")
        let save = app.buttons["annotation-expanded-editor-save"]
        let failed = app.staticTexts["The editor could not finish"]
        let result = await XCTWaiter.fulfillment(of: [XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in (host.count == 1 && save.isEnabled) || failed.exists }, object: nil
        )], timeout: 120)
        XCTAssertEqual(result, .completed)
        XCTAssertFalse(failed.exists)
        XCTAssertEqual(host.count, 1)
        XCTAssertTrue(save.isEnabled)
        return host.firstMatch
    }

    @MainActor
    private func uniqueBody(_ value: String, in host: XCUIElement) async throws -> XCUIElement {
        let query = host.textViews.matching(NSPredicate(format: "value == %@", value))
        let result = await XCTWaiter.fulfillment(of: [XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "count == 1"), object: query
        )], timeout: 20)
        XCTAssertEqual(result, .completed)
        XCTAssertEqual(query.count, 1)
        let body = query.firstMatch
        XCTAssertTrue(body.isHittable)
        XCTAssertFalse(body.frame.isEmpty)
        XCTAssertFalse(body.identifier == "annotation-note-text" || body.identifier == "reader-text")
        XCTAssertEqual(body.value as? String, value)
        return body
    }

    @MainActor
    private func assertTwoBodies(_ first: String, _ second: String, in host: XCUIElement) async throws {
        let a = try await uniqueBody(first, in: host)
        let b = try await uniqueBody(second, in: host)
        XCTAssertNotEqual(a.frame, b.frame, "Two real original UITextViews must render the saved blocks")
        XCTAssertEqual(host.textViews.matching(NSPredicate(format: "value IN %@", [first, second])).count, 2)
    }

    @MainActor
    private func requireTypedFragment(_ fragment: String, in host: XCUIElement) async throws {
        // RTL insertion need not be at the visual right edge. This assertion
        // observes the actual unsaved edit without assuming its caret position.
        let query = host.textViews.matching(NSPredicate(format: "value CONTAINS %@", fragment))
        let result = await XCTWaiter.fulfillment(of: [XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "count == 1"), object: query
        )], timeout: 20)
        XCTAssertEqual(result, .completed)
        XCTAssertEqual(query.count, 1)
        XCTAssertTrue(query.firstMatch.isHittable)
    }

    @MainActor
    private func blankBody(after text: String, in host: XCUIElement) async throws -> XCUIElement {
        let preceding = host.textViews.matching(NSPredicate(format: "value == %@", text))
        let empty = host.textViews.matching(NSPredicate(format: "value == %@ OR value == nil", ""))
        func candidates() -> [XCUIElement] {
            guard preceding.count == 1 else { return [] }
            let bottom = preceding.firstMatch.frame.maxY
            return empty.allElementsBoundByIndex.filter {
                $0.isHittable && !$0.frame.isEmpty && $0.frame.minY >= bottom - 1
            }
        }
        // The normal editor may also have an empty title. Require the newly
        // rendered body below the previous block, never the title above it.
        let result = await XCTWaiter.fulfillment(of: [XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in candidates().count == 1 }, object: nil
        )], timeout: 20)
        XCTAssertEqual(result, .completed)
        let actual = candidates()
        XCTAssertEqual(actual.count, 1)
        return try XCTUnwrap(actual.first)
    }


    // These journeys use the original account UI and a dedicated real-network
    // development account. Its recovery key is never an app launch argument,
    // SDK constructor input, log message, attachment, or committed fixture.
    @MainActor
    func testOrdinarySharedNoteUpdatesSameObjectAndReceivesSavedContent() async throws {
        var context = try await createAndShareOrdinaryNativeNote(prefix: "Exchange")
        let shared = context.saved
        try editAnnotation(app.buttons[context.rowIdentifier])
        try await openExpandedEditorFromPicker()
        let host = try await expandedHost()
        let discarded = " private-only-" + UUID().uuidString
        let second = try await uniqueBody(context.secondText, in: host)
        second.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)).tap()
        second.typeText(discarded)
        try await requireTypedFragment(discarded, in: host)
        tap(app.buttons["annotation-expanded-editor-close"])
        tap(app.buttons["Discard draft"])
        try await waitForAbsence(app.textViews["annotation-note-text"])
        XCTAssertEqual(try readCanonicalRow(context.rowID), shared)

        // Read the actual original copy after discarding the private edit.
        // Reading/closing the review must not modify the local canonical row.
        try await openOrdinaryNativeRead(context, updating: false)
        let review = app.descendants(matching: .any)["annotation-anytype-receive-review"]
        XCTAssertTrue(review.waitForExistence(timeout: 120))
        XCTAssertFalse(review.staticTexts.matching(NSPredicate(
            format: "label CONTAINS %@", discarded)).firstMatch.exists)
        XCTAssertTrue(review.staticTexts.matching(NSPredicate(
            format: "label CONTAINS %@", context.secondText)).firstMatch.exists)
        tap(app.buttons["annotation-anytype-receive-close"])
        try await waitForAbsence(app.textViews["annotation-note-text"])
        XCTAssertEqual(try readCanonicalRow(context.rowID), shared)
        attachExchangeStorage(shared, stage: "discard-remained-private", objectID: context.objectID)

        context = try await editAndSaveOrdinaryNativeNote(context, suffix: " saved-update")
        let beforeUpdate = try nativeHistoryRecords(context.saved.uuid,
            suffix: ".native-revision-history",
            schema: "otzaria.original.annotation.revision-result.v1")
        try await openOrdinaryNativeRead(context, updating: true)
        let accept = app.buttons["annotation-anytype-update-accept"]
        XCTAssertTrue(accept.waitForExistence(timeout: 120))
        tap(accept)
        let confirm = app.buttons.matching(NSPredicate(
            format: "label == %@", "Update this copy in Anytype")).allElementsBoundByIndex.filter(\.isHittable)
        try nativeRequire(confirm.count == 1, "Require one actual update confirmation")
        tap(try XCTUnwrap(confirm.first))
        let verified = app.descendants(matching: .any)["annotation-anytype-update-verified"]
        XCTAssertTrue(verified.waitForExistence(timeout: 120))
        XCTAssertFalse(app.descendants(matching: .any)["annotation-anytype-update-unverified"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["annotation-anytype-update-conflict"].exists)
        _ = try verifyNewNativeHistory(context, previous: beforeUpdate,
            suffix: ".native-revision-history", schema: "otzaria.original.annotation.revision-result.v1")
        XCTAssertEqual(try readCanonicalRow(context.rowID), context.saved)
        tap(app.buttons["annotation-anytype-receive-close"])
        try await waitForAbsence(app.textViews["annotation-note-text"])
        attachExchangeStorage(context.saved, stage: "same-object-update", objectID: context.objectID)

        try await openOrdinaryNativeRead(context, updating: false)
        let receive = app.buttons["annotation-anytype-receive-accept"]
        XCTAssertTrue(receive.waitForExistence(timeout: 120))
        tap(receive)
        let use = app.buttons.matching(NSPredicate(
            format: "label == %@", "Use the Anytype version here")).allElementsBoundByIndex.filter(\.isHittable)
        try nativeRequire(use.count == 1, "Require one actual receive confirmation")
        tap(try XCTUnwrap(use.first))
        XCTAssertTrue(app.descendants(matching: .any)["annotation-anytype-receive-saved"]
            .waitForExistence(timeout: 120))
        let received = try readCanonicalRow(context.rowID)
        XCTAssertEqual(received.id, context.saved.id)
        XCTAssertEqual(received.uuid, context.saved.uuid)
        XCTAssertEqual(received.revision, context.saved.revision + 1)
        XCTAssertNotNil(received.body)
        XCTAssertTrue(received.preview.contains(context.firstText))
        XCTAssertTrue(received.preview.contains(context.secondText))
        tap(app.buttons["annotation-anytype-receive-close"])
        try await waitForAbsence(app.textViews["annotation-note-text"])
        context.saved = received
        try await coldReopenOrdinaryNativeNote(context)
        attachExchangeStorage(received, stage: "received-and-cold-reopened", objectID: context.objectID)
    }

    @MainActor
    func testOrdinaryNativeCopyChiddushLifecyclePreservesIdentity() async throws {
        try await exerciseOrdinaryNativeLifecycle(role: "chiddush", title: "Chiddush",
            promotion: "Turn into a chiddush")
    }

    @MainActor
    func testOrdinaryNativeCopyArticleLifecyclePreservesIdentity() async throws {
        try await exerciseOrdinaryNativeLifecycle(role: "article", title: "Article",
            promotion: "Turn into an article")
    }

    @MainActor
    func testOrdinaryNativeCopyResearchLifecyclePreservesIdentity() async throws {
        try await exerciseOrdinaryNativeLifecycle(role: "research", title: "Research",
            promotion: "Turn into research")
    }

    private struct OrdinaryNativeExchangeContext {
        let rowIdentifier: String
        let rowID: Int64
        let firstText: String
        var secondText: String
        var saved: CanonicalRow
        let objectID: String
    }

    private struct OrdinaryNetworkFixture {
        let accountID: String
        let spaceID: String
        let spaceTitle: String
        let protectedRoot: String
        let keyPath: String

        private struct Pointer: Decodable {
            let account_id: String
            let space_id: String
            let object_id: String
            let space_title: String?
        }

        static func load() throws -> Self {
            guard let path = ProcessInfo.processInfo.environment["OTZARIA_ANYTYPE_NETWORK_FIXTURE_ROOT"] else {
                return .init(accountID: "AA5y2wipdZPPGiMoK3hckf6DUJQHHehNPt6BgyenPamSnfQm", spaceID: "bafyreigdy7rjfil42wczgnam5njdwy5e2pcio23p2jls4ycgtzmp3usdqa.2xu9o61hnno0b",
                             spaceTitle: "Otzaria original network acceptance", protectedRoot: "bafyreiarjeh5gi2eb6cespoglsvraum4ku226iainadbhfkncyvsavgadm", keyPath: "/Users/m1/builds/anytype-original-network-acceptance-20261125/run-1-private/development-mnemonic.private")
            }
            let root = URL(fileURLWithPath: path, isDirectory: true)
            let pointerURL = root.appendingPathComponent("source-pointer.json")
            let info = try pointerURL.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey])
            guard root.path == path, root.resolvingSymlinksInPath().path == path,
                  info.isRegularFile == true, info.isSymbolicLink != true,
                  let size = info.fileSize, (1...4096).contains(size) else {
                throw OrdinaryNativeAcceptanceError.failed("Invalid owned Anytype network fixture")
            }
            let pointer = try JSONDecoder().decode(Pointer.self, from: Data(contentsOf: pointerURL))
            let identities = [pointer.account_id, pointer.space_id, pointer.object_id]
            guard identities.allSatisfy({ (20...180).contains($0.utf8.count)
                && $0.utf8.allSatisfy { (48...57).contains($0) || (65...90).contains($0)
                    || (97...122).contains($0) || $0 == 46 } }) else {
                throw OrdinaryNativeAcceptanceError.failed("Invalid original account or Space identity")
            }
            let title = pointer.space_title ?? "Otzaria original network acceptance"
            guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  title.utf8.count <= 256 else {
                throw OrdinaryNativeAcceptanceError.failed("Invalid original Space display name")
            }
            return .init(accountID: pointer.account_id, spaceID: pointer.space_id,
                         spaceTitle: title, protectedRoot: pointer.object_id,
                         keyPath: root.appendingPathComponent("development-mnemonic.private").path)
        }
    }

    private enum OrdinaryNativeAcceptanceError: Error { case failed(String) }

    private func nativeRequire(_ value: Bool, _ message: String) throws {
        guard value else {
            XCTFail(message)
            throw OrdinaryNativeAcceptanceError.failed(message)
        }
    }

    @MainActor
    private func createAndShareOrdinaryNativeNote(prefix: String) async throws -> OrdinaryNativeExchangeContext {
        try nativeRequire(ProcessInfo.processInfo.environment["OTZARIA_ANYTYPE_NETWORK_UI"] == "test-owned-original-account",
            "This journey requires the explicit private development-account route")
        for key in ["OTZARIA_ORIGINAL_EDITOR_QUALIFICATION", "OTZARIA_ORIGINAL_EDITOR_PROCESS_RESUME"] {
            XCTAssertNil(ProcessInfo.processInfo.environment[key])
        }
        XCTAssertTrue(isPad)
        XCUIDevice.shared.orientation = .landscapeLeft
        if pairedProduction != nil {
            try await launchPairedProductionReader()
        } else {
            launchReader(scenario: "readerDetail", backend: "otzaria", language: "en", recordViewport: true)
        }
        XCTAssertFalse(app.launchArguments.contains("-smokeBypassBootstrap"))
        XCTAssertNil(app.launchEnvironment["OTZARIA_ANYTYPE_NETWORK_UI"])
        XCTAssertNil(app.launchEnvironment["OTZARIA_ORIGINAL_EDITOR_QUALIFICATION"])
        XCTAssertNil(app.launchEnvironment["OTZARIA_ORIGINAL_EDITOR_PROCESS_RESUME"])
        assertReaderHasText()
        try await openAnnotations()
        let previous = Set(annotationRows().allElementsBoundByIndex.map(\.identifier))
        tap(app.navigationBars["Annotations"].buttons["Close"])
        tap(try originalStudyToolsActionInWindow())
        tap(app.segmentedControls["torah-inspector-tools"].buttons["Notes"])
        tap(app.buttons["torah-inspector-add-note"])
        let quick = app.textViews["annotation-note-text"]
        XCTAssertTrue(quick.waitForExistence(timeout: 15))
        let first = prefix + " original UI " + UUID().uuidString
        let second = "Hebrew source \u{05ea}\u{05d5}\u{05e8}\u{05d4} " + UUID().uuidString
        tap(quick); quick.typeText(first)
        tap(app.buttons["annotation-save-toolbar"])
        try await waitForAbsence(quick)
        tap(app.buttons["torah-inspector-close"])
        try await openAnnotations()
        let row = try await newAnnotationRow(previous: previous)
        let identifier = row.identifier
        let rowID = try XCTUnwrap(Int64(identifier.dropFirst("original-book-annotation-".count)))
        try editAnnotation(row)
        try await openExpandedEditorFromPicker()
        let host = try await expandedHost()
        let body = try await uniqueBody(first, in: host)
        body.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)).tap()
        body.typeText("\n")
        let blank = try await blankBody(after: first, in: host)
        tap(blank); blank.typeText(second)
        try await assertTwoBodies(first, second, in: host)
        tap(app.buttons["annotation-expanded-editor-save"])
        XCTAssertTrue(app.staticTexts["Note saved"].waitForExistence(timeout: 120))
        let saved = try readCanonicalRow(rowID)
        try nativeRequire(saved.body != nil, "The ordinary native editor must save an actual rich body")
        tap(app.buttons["annotation-expanded-editor-close"])
        try await waitForAbsence(quick)
        try editAnnotation(app.buttons[identifier])
        try await waitForEnabled(app.buttons["annotation-anytype-share-open"])
        tap(app.buttons["annotation-anytype-share-open"])
        try await selectOriginalDevelopmentSpace(accountViewID: "annotation-anytype-original-account")
        let fixture = try OrdinaryNetworkFixture.load()
        let selected = app.staticTexts["annotation-anytype-selected-space"]
        XCTAssertTrue(selected.waitForExistence(timeout: 120))
        try nativeRequire(selected.label == fixture.spaceID,
            "Refuse to send unless the original UI selected the exact test-owned Space")
        let send = app.buttons["annotation-anytype-share-confirm"]
        try await waitForEnabled(send)
        tap(send)
        XCTAssertTrue(app.descendants(matching: .any)["annotation-anytype-native-copy-verified"]
            .waitForExistence(timeout: 120))
        let imports = try nativeHistoryRecords(saved.uuid, suffix: ".native-import-history",
            schema: "otzaria.original.annotation.native-commit.v1")
        try nativeRequire(imports.count == 1, "One ordinary send must produce one actual import receipt")
        let record = try XCTUnwrap(imports.values.first)
        try nativeRequire(record["status"] as? String == "LOCAL_NATIVE_IMPORT_READBACK_VERIFIED",
            "The original import must have genuine readback")
        try nativeRequire(record["accountID"] as? String == fixture.accountID
            && record["spaceID"] as? String == fixture.spaceID,
            "The receipt must belong to the genuine test-owned account and Space")
        try nativeRequire(record["annotationUUID"] as? String == saved.uuid.uuidString
            && (record["savedRevision"] as? NSNumber)?.int64Value == saved.revision
            && record["payloadDigest"] as? String == saved.payloadDigest
            && record["bodyDigest"] as? String == saved.body.map(Self.sha256),
            "The actual import must bind the saved local note exactly")
        try verifyNativeResponse(record)
        let objectID = try XCTUnwrap(record["objectID"] as? String)
        try nativeRequire(!objectID.isEmpty && objectID != fixture.protectedRoot,
            "UI must create its own root and preserve the independent peer regression object")
        XCTAssertEqual(try readCanonicalRow(rowID), saved)
        tap(app.buttons["annotation-anytype-share-close"])
        try await waitForAbsence(quick)
        attachExchangeStorage(saved, stage: "ordinary-native-copy", objectID: objectID)
        return .init(rowIdentifier: identifier, rowID: rowID, firstText: first,
            secondText: second, saved: saved, objectID: objectID)
    }

    @MainActor
    private func selectOriginalDevelopmentSpace(accountViewID: String) async throws {
        let fixture = try OrdinaryNetworkFixture.load()
        let account = app.descendants(matching: .any)[accountViewID]
        XCTAssertTrue(account.waitForExistence(timeout: 120))
        let login = account.buttons["I already have a key"]
        let space = account.buttons.matching(NSPredicate(format: "label == %@", fixture.spaceTitle))
        let ready = await XCTWaiter.fulfillment(of: [XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in login.exists || space.count > 0 }, object: nil)], timeout: 120)
        XCTAssertEqual(ready, .completed)
        if login.exists {
            try await selectOriginalDevelopmentNetworkIfNeeded(account)
            tap(login)
            let fields = account.textViews
            XCTAssertTrue(fields.firstMatch.waitForExistence(timeout: 30))
            try nativeRequire(fields.count == 1, "Require the original single recovery-key field")
            let file = URL(fileURLWithPath: fixture.keyPath)
            let values = try file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
            let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
            try nativeRequire(values.isRegularFile == true && values.isSymbolicLink != true
                && (values.fileSize ?? 0) > 0 && (values.fileSize ?? 0) < 2048
                && ((attributes[.posixPermissions] as? NSNumber)?.intValue ?? 0o777) & 0o077 == 0,
                "Only the retained private development fixture may enter the original login UI")
            let phrase = try String(contentsOf: file, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
            // Paste through the original UIKit editing menu. No typeText call,
            // assertion, attachment or test log receives the recovery-key value.
            UIPasteboard.general.setItems([["public.utf8-plain-text": phrase]], options: [
                .localOnly: true, .expirationDate: Date().addingTimeInterval(120)
            ])
            defer { UIPasteboard.general.items = [] }
            let field = fields.firstMatch
            tap(field); field.press(forDuration: 1)
            let menuPaste = app.menuItems["Paste"]
            let buttonPaste = app.buttons["Paste"]
            let pasteReady = await XCTWaiter.fulfillment(of: [XCTNSPredicateExpectation(
                predicate: NSPredicate { _, _ in menuPaste.exists || buttonPaste.exists }, object: nil)], timeout: 15)
            XCTAssertEqual(pasteReady, .completed)
            if menuPaste.exists && menuPaste.isHittable { tap(menuPaste) }
            else { try nativeRequire(buttonPaste.exists && buttonPaste.isHittable, "Original Paste must be visible"); tap(buttonPaste) }
            if app.alerts.buttons["Allow Paste"].waitForExistence(timeout: 2) {
                tap(app.alerts.buttons["Allow Paste"])
            }
            let enter = account.buttons["Enter"]
            try await waitForEnabled(enter)
            tap(enter)
            XCTAssertTrue(space.firstMatch.waitForExistence(timeout: 120))
        }
        try nativeRequire(space.count == 1, "Require one real original picker row for the owned Space")
        tap(space.firstMatch)
        // Evidence may resume only after the credential UI has gone away.
        let closed = await XCTWaiter.fulfillment(of: [XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"), object: account)], timeout: 120)
        XCTAssertEqual(closed, .completed)
    }

    @MainActor
    private func openOrdinaryNativeRead(_ context: OrdinaryNativeExchangeContext, updating: Bool) async throws {
        try editAnnotation(app.buttons[context.rowIdentifier])
        let open = app.buttons[updating ? "annotation-anytype-update-open" : "annotation-anytype-receive-open"]
        try await waitForEnabled(open); tap(open)
        try await selectOriginalDevelopmentSpace(accountViewID: "annotation-anytype-receive-account")
        let read = app.buttons["annotation-anytype-receive-read"]
        try await waitForEnabled(read)
        tap(read)
    }

    @MainActor
    private func editAndSaveOrdinaryNativeNote(_ original: OrdinaryNativeExchangeContext,
                                              suffix: String) async throws -> OrdinaryNativeExchangeContext {
        var context = original
        try editAnnotation(app.buttons[context.rowIdentifier])
        try await openExpandedEditorFromPicker()
        let host = try await expandedHost()
        let second = try await uniqueBody(context.secondText, in: host)
        second.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)).tap()
        second.typeText(suffix)
        context.secondText += suffix
        try await assertTwoBodies(context.firstText, context.secondText, in: host)
        tap(app.buttons["annotation-expanded-editor-save"])
        XCTAssertTrue(app.staticTexts["Note saved"].waitForExistence(timeout: 120))
        context.saved = try readCanonicalRow(context.rowID)
        XCTAssertEqual(context.saved.uuid, original.saved.uuid)
        XCTAssertEqual(context.saved.revision, original.saved.revision + 1)
        XCTAssertNotEqual(context.saved.body, original.saved.body)
        tap(app.buttons["annotation-expanded-editor-close"])
        try await waitForAbsence(app.textViews["annotation-note-text"])
        return context
    }

    @MainActor
    private func exerciseOrdinaryNativeLifecycle(role: String, title: String, promotion: String) async throws {
        var context = try await createAndShareOrdinaryNativeNote(prefix: title)
        try await manageOrdinaryNativeCopy(context, currentType: "Annotation",
            action: "Archive this copy", wireAction: "archive", archived: true, resultingRole: nil)
        try await manageOrdinaryNativeCopy(context, currentType: "Annotation",
            action: "Restore this copy", wireAction: "restore", archived: false, resultingRole: nil)
        try await manageOrdinaryNativeCopy(context, currentType: "Annotation",
            action: promotion, wireAction: "promote", archived: false, resultingRole: role)
        context = try await editAndSaveOrdinaryNativeNote(context, suffix: " updated-" + role)
        try await manageOrdinaryNativeCopy(context, currentType: title,
            action: "Update this document from the saved note", wireAction: "replace-promoted-document",
            archived: false, resultingRole: role)
        try await manageOrdinaryNativeCopy(context, currentType: title,
            action: "Archive this copy", wireAction: "archive", archived: true, resultingRole: role)
        try await manageOrdinaryNativeCopy(context, currentType: title,
            action: "Restore this copy", wireAction: "restore", archived: false, resultingRole: role)
        try await manageOrdinaryNativeCopy(context, currentType: title,
            action: "Return to an annotation", wireAction: "revert-promotion", archived: false, resultingRole: nil)
        try await coldReopenOrdinaryNativeNote(context)
        attachExchangeStorage(context.saved, stage: role + "-lifecycle-cold", objectID: context.objectID)
    }

    @MainActor
    private func chooseOriginalManagePicker(_ identifier: String, option: String) throws {
        let picker = app.descendants(matching: .any)[identifier]
        try nativeRequire(picker.exists && picker.isHittable, "Require the original manage picker")
        tap(picker)
        let choices = app.buttons.matching(NSPredicate(format: "label == %@", option))
            .allElementsBoundByIndex.filter(\.isHittable)
        try nativeRequire(choices.count == 1, "Require one actual picker option: " + option)
        tap(try XCTUnwrap(choices.first))
    }

    @MainActor
    private func manageOrdinaryNativeCopy(_ context: OrdinaryNativeExchangeContext,
        currentType: String, action: String, wireAction: String, archived: Bool, resultingRole: String?) async throws {
        let previous = try nativeHistoryRecords(context.saved.uuid, suffix: ".native-lifecycle-history",
            schema: "otzaria.original.annotation.lifecycle-result.v1")
        try editAnnotation(app.buttons[context.rowIdentifier])
        let open = app.buttons["annotation-anytype-manage-open"]
        try await waitForEnabled(open); tap(open)
        try await selectOriginalDevelopmentSpace(accountViewID: "annotation-anytype-manage-account")
        try chooseOriginalManagePicker("annotation-anytype-manage-copy", option: "Shared copy 1")
        try chooseOriginalManagePicker("annotation-anytype-manage-type", option: currentType)
        try chooseOriginalManagePicker("annotation-anytype-manage-action", option: action)
        tap(app.buttons["annotation-anytype-manage-read"])
        XCTAssertTrue(app.descendants(matching: .any)["annotation-anytype-manage-review"]
            .waitForExistence(timeout: 120))
        let apply = app.buttons["annotation-anytype-manage-apply"]
        try await waitForEnabled(apply); tap(apply)
        let confirm = app.buttons["annotation-anytype-manage-confirm"]
        try await waitForEnabled(confirm); tap(confirm)
        XCTAssertTrue(app.descendants(matching: .any)["annotation-anytype-manage-verified"]
            .waitForExistence(timeout: 120))
        let record = try verifyNewNativeHistory(context, previous: previous,
            suffix: ".native-lifecycle-history", schema: "otzaria.original.annotation.lifecycle-result.v1")
        let actualAction = try XCTUnwrap(record["action"] as? [String: Any])
        XCTAssertEqual(actualAction["name"] as? String, wireAction)
        XCTAssertEqual(actualAction["role"] as? String, wireAction == "promote" ? resultingRole : nil)
        XCTAssertEqual(record["isArchived"] as? Bool, archived)
        XCTAssertEqual(record["documentRole"] as? String, resultingRole)
        XCTAssertEqual(try readCanonicalRow(context.rowID), context.saved,
            "Managing the original shared copy must not replace the private saved local note")
        tap(app.buttons["annotation-anytype-manage-close"])
        try await waitForAbsence(app.textViews["annotation-note-text"])
        attachExchangeStorage(context.saved, stage: (resultingRole ?? "annotation") + "-" + wireAction,
            objectID: context.objectID)
    }

    @MainActor
    private func coldReopenOrdinaryNativeNote(_ context: OrdinaryNativeExchangeContext) async throws {
        let args = app.launchArguments, environment = app.launchEnvironment
        if pairedProduction != nil {
            try await pairedRelaunchOriginalReader()
        } else {
            app.terminate()
            XCTAssertTrue(app.wait(for: .notRunning, timeout: 15))
            app.launch()
            XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        }
        XCTAssertEqual(app.launchArguments, args); XCTAssertEqual(app.launchEnvironment, environment)
        assertReaderHasText()
        try await openAnnotations()
        try editAnnotation(app.buttons[context.rowIdentifier])
        try await openExpandedEditorFromPicker()
        let host = try await expandedHost()
        try await assertTwoBodies(context.firstText, context.secondText, in: host)
        XCTAssertEqual(try readCanonicalRow(context.rowID), context.saved)
        tap(app.buttons["annotation-expanded-editor-close"])
        tap(app.buttons["Discard draft"])
        try await waitForAbsence(app.textViews["annotation-note-text"])
    }

    @MainActor
    private func nativeHistoryRecords(_ annotation: UUID, suffix: String,
                                      schema: String) throws -> [String: [String: Any]] {
        try nativeRequire([".native-import-history", ".native-revision-history", ".native-lifecycle-history"]
            .contains(suffix), "The reader is restricted to the original local history directories")
        let container = try ordinaryNativeContainer()
        let parent = container.appendingPathComponent("Library/Application Support/Maktabah-Debug")
        let directory = parent.appendingPathComponent("Annotations.sqlite" + suffix)
            .appendingPathComponent(annotation.uuidString)
        try nativeRequire(directory.standardizedFileURL.resolvingSymlinksInPath() == directory.standardizedFileURL,
            "No history path alias may redirect this read")
        guard FileManager.default.fileExists(atPath: directory.path) else { return [:] }
        let keys: [URLResourceKey] = [.isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey, .fileSizeKey]
        let enumerator = try XCTUnwrap(FileManager.default.enumerator(at: directory,
            includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]))
        var result: [String: [String: Any]] = [:]
        var visited = 0
        for case let url as URL in enumerator {
            visited += 1
            try nativeRequire(visited <= 160, "Bound the history of this fresh UI-owned note")
            let values = try url.resourceValues(forKeys: Set(keys))
            try nativeRequire(values.isSymbolicLink != true, "History readers do not follow aliases")
            if values.isDirectory == true { continue }
            try nativeRequire(values.isRegularFile == true && (values.fileSize ?? 0) <= 64 * 1024 * 1024,
                "Require a bounded actual history file")
            guard url.pathExtension == "json" else { continue }
            let bytes = try Data(contentsOf: url)
            let record = try XCTUnwrap(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
            if record["schema"] as? String == schema { result[url.path] = record }
        }
        return result
    }

    private func verifyNativeResponse(_ record: [String: Any]) throws {
        try nativeRequire(record["remoteDeviceAcknowledgement"] as? Bool == false,
            "A local native readback must not manufacture a remote-device acknowledgement")
        let bytes = try XCTUnwrap((record["nativeResponseBytes"] as? String).flatMap { Data(base64Encoded: $0) })
        try nativeRequire(!bytes.isEmpty && Self.sha256(bytes) == record["nativeResponseSHA256"] as? String,
            "The retained original native response must match its digest")
    }

    @MainActor
    private func verifyNewNativeHistory(_ context: OrdinaryNativeExchangeContext,
        previous: [String: [String: Any]], suffix: String, schema: String) throws -> [String: Any] {
        let after = try nativeHistoryRecords(context.saved.uuid, suffix: suffix, schema: schema)
        let added = Set(after.keys).subtracting(previous.keys)
        try nativeRequire(added.count == 1, "One explicit UI action must produce one new result")
        let record = try XCTUnwrap(after[try XCTUnwrap(added.first)])
        try nativeRequire(record["kind"] as? String == "verified"
            && record["objectID"] as? String == context.objectID,
            "The actual original readback must verify the same native root")
        let fixture = try OrdinaryNetworkFixture.load()
        let source = try XCTUnwrap(record["source"] as? [String: Any])
        try nativeRequire(source["accountID"] as? String == fixture.accountID
            && source["spaceID"] as? String == fixture.spaceID
            && source["annotationUUID"] as? String == context.saved.uuid.uuidString
            && (source["savedRevision"] as? NSNumber)?.int64Value == context.saved.revision,
            "The action must retain the captured real account, Space and local note")
        try verifyNativeResponse(record)
        return record
    }

    private func attachExchangeStorage(_ row: CanonicalRow, stage: String, objectID: String) {
        let value: [String: Any] = [
            "stage": stage, "annotation_id": row.id, "annotation_uuid": row.uuid.uuidString,
            "revision": row.revision, "payload_sha256": row.payloadDigest ?? "",
            "native_body_sha256": row.body.map(Self.sha256) ?? "",
            "native_object_id": objectID, "remote_device_acknowledgement": false,
            "sqlite_open_mode": "read-only", "qualification_mode": false
        ]
        guard let bytes = try? JSONSerialization.data(withJSONObject: value, options: [.sortedKeys]) else {
            XCTFail("The actual exchange observation must serialize"); return
        }
        let attachment = XCTAttachment(data: bytes, uniformTypeIdentifier: "public.json")
        attachment.name = "ordinary-exchange-" + stage; attachment.lifetime = .keepAlways; add(attachment)
        print("ORDINARY_NATIVE_EXCHANGE " + String(decoding: bytes, as: UTF8.self))
    }

    private struct CanonicalRow: Equatable {
        let id: Int64
        let uuid: UUID
        let preview: String
        let revision: Int64
        let payloadDigest: String?
        let payload: Data?
        let body: Data?
        let mutationID: String?
        let sourceDigest: String?
    }

    @MainActor
    private func readCanonicalRow(_ rowID: Int64,
                                  expectedBodyFormat: String = "anytype.native-protobuf-archive") throws -> CanonicalRow {
        let container: URL
        let databaseURL: URL
        if pairedProduction != nil {
            container = try ordinaryNativeContainer()
            databaseURL = container.appendingPathComponent("Library/Application Support/Maktabah-Debug/Annotations.sqlite")
        } else {
            let initialPath = try XCTUnwrap(ProcessInfo.processInfo.environment["OTZARIA_ANNOTATION_ACCEPTANCE_DATABASE"])
            XCTAssertTrue(initialPath.hasPrefix("/"))
            let initialDatabase = URL(fileURLWithPath: initialPath)
            let initialContainer = (0..<4).reduce(initialDatabase) { value, _ in value.deletingLastPathComponent() }
            // XCTest can relocate the installed app's data container. Reuse the
            // original UUID-bound workspace observer to resolve its current home.
            let sidecar = try workspaceSidecarURL()
            container = (0..<6).reduce(sidecar) { value, _ in value.deletingLastPathComponent() }
            XCTAssertEqual(container.deletingLastPathComponent(), initialContainer.deletingLastPathComponent())
            XCTAssertEqual(container.resolvingSymlinksInPath().standardizedFileURL, container.standardizedFileURL)
            databaseURL = container.appendingPathComponent("Library/Application Support/Maktabah-Debug/Annotations.sqlite")
            XCTAssertEqual(initialDatabase.lastPathComponent, databaseURL.lastPathComponent)
        }
        let preferences = container.appendingPathComponent("Library/Preferences/com.davidpovarsky.chavrusatext.plist")
        if FileManager.default.fileExists(atPath: preferences.path) {
            let values = try XCTUnwrap(PropertyListSerialization.propertyList(
                from: Data(contentsOf: preferences), format: nil) as? [String: Any])
            XCTAssertTrue(values["annotations_FolderPath"] == nil, "No selected-folder bookmark may be replaced")
            XCTAssertFalse(values["use_icloud_for_annotations"] as? Bool ?? false)
        }
        let path = databaseURL.path
        var connection: OpaquePointer?
        XCTAssertEqual(sqlite3_open_v2(path, &connection, SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX, nil), SQLITE_OK)
        let database = try XCTUnwrap(connection)
        defer { sqlite3_close(database) }
        XCTAssertEqual(sqlite3_db_readonly(database, "main"), 1)
        // The original read path does not create exchange tables. A newly
        // saved plain note can therefore have no ledger until its first rich
        // commit. Observe that absence; never install a fixture schema here.
        var schemaStatement: OpaquePointer?
        XCTAssertEqual(sqlite3_prepare_v2(database,
            "SELECT count(*) FROM sqlite_master WHERE type = 'table' AND name IN ('otzaria_annotation_exchange_heads', 'otzaria_annotation_exchange_versions')",
            -1, &schemaStatement, nil), SQLITE_OK)
        let schema = try XCTUnwrap(schemaStatement)
        defer { sqlite3_finalize(schema) }
        XCTAssertEqual(sqlite3_step(schema), SQLITE_ROW)
        let schemaCount = sqlite3_column_int(schema, 0)
        XCTAssertTrue(schemaCount == 0 || schemaCount == 2, "Partial native ledger schema is not a plain note")
        XCTAssertEqual(sqlite3_step(schema), SQLITE_DONE)
        let sql = schemaCount == 0 ? """
            SELECT id, ckRecordId, COALESCE(note, ''), NULL, NULL, NULL, NULL, NULL
            FROM annotations WHERE id = ?
            """ : """
            SELECT a.id, a.ckRecordId, COALESCE(a.note, ''), h.revision,
                   v.payload_digest, v.payload_base64, v.mutation_id, v.source_digest
            FROM annotations AS a
            LEFT JOIN otzaria_annotation_exchange_heads AS h
              ON h.namespace = 'otzaria.local.annotation' AND lower(h.annotation_uuid) = lower(a.ckRecordId)
            LEFT JOIN otzaria_annotation_exchange_versions AS v
              ON v.namespace = h.namespace AND v.annotation_uuid = h.annotation_uuid AND v.revision = h.revision
            WHERE a.id = ?
            """
        var statement: OpaquePointer?
        XCTAssertEqual(sqlite3_prepare_v2(database, sql, -1, &statement, nil), SQLITE_OK)
        let prepared = try XCTUnwrap(statement)
        defer { sqlite3_finalize(prepared) }
        XCTAssertEqual(sqlite3_bind_int64(prepared, 1, rowID), SQLITE_OK)
        XCTAssertEqual(sqlite3_step(prepared), SQLITE_ROW)
        func text(_ column: Int32) throws -> String? {
            if sqlite3_column_type(prepared, column) == SQLITE_NULL { return nil }
            XCTAssertEqual(sqlite3_column_type(prepared, column), SQLITE_TEXT)
            XCTAssertLessThanOrEqual(sqlite3_column_bytes(prepared, column), 2_200_000)
            return String(cString: try XCTUnwrap(sqlite3_column_text(prepared, column)))
        }
        let id = sqlite3_column_int64(prepared, 0)
        let uuid = try XCTUnwrap(UUID(uuidString: try XCTUnwrap(text(1))))
        let preview = try XCTUnwrap(text(2))
        let revision = sqlite3_column_type(prepared, 3) == SQLITE_NULL ? 0 : sqlite3_column_int64(prepared, 3)
        let payloadDigest = try text(4)
        let encoded = try text(5)
        let mutationID = try text(6)
        let sourceDigest = try text(7)
        XCTAssertEqual(sqlite3_step(prepared), SQLITE_DONE, "Exactly one actual current version is allowed")
        var payload: Data?
        var body: Data?
        if let encoded {
            let bytes = try XCTUnwrap(Data(base64Encoded: encoded))
            XCTAssertEqual(bytes.base64EncodedString(), encoded)
            XCTAssertEqual(Self.sha256(bytes), payloadDigest)
            let envelope = try XCTUnwrap(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
            XCTAssertEqual(envelope["schemaVersion"] as? Int, 1)
            XCTAssertEqual(envelope["namespace"] as? String, "otzaria.local.annotation")
            XCTAssertEqual(UUID(uuidString: try XCTUnwrap(envelope["annotationUUID"] as? String)), uuid)
            XCTAssertEqual(envelope["deletionState"] as? String, "active")
            XCTAssertEqual(envelope["textPreview"] as? String, preview)
            let rich = try XCTUnwrap(envelope["richBody"] as? [String: Any])
            XCTAssertEqual(rich["format"] as? String, expectedBodyFormat)
            XCTAssertEqual(rich["formatVersion"] as? Int, 1)
            let richEncoded = try XCTUnwrap(rich["bytesBase64"] as? String)
            let richBytes = try XCTUnwrap(Data(base64Encoded: richEncoded))
            XCTAssertEqual(richBytes.base64EncodedString(), richEncoded)
            if expectedBodyFormat == "anytype.native-protobuf-archive" {
                XCTAssertEqual(richBytes.prefix(8), Data([0x41, 0x54, 0x4f, 0x53, 0x4e, 0x41, 0x50, 0]))
            } else {
                XCTAssertTrue(["markdown", "asciidoc"].contains(expectedBodyFormat))
                XCTAssertNotNil(String(data: richBytes, encoding: .utf8))
            }
            XCTAssertEqual(sourceDigest?.count, 64)
            XCTAssertNotNil(mutationID.flatMap(UUID.init(uuidString:)))
            payload = bytes
            body = richBytes
        } else {
            XCTAssertEqual(revision, 0, "An existing head cannot lose its committed envelope")
            XCTAssertNil(payloadDigest)
        }
        return CanonicalRow(id: id, uuid: uuid, preview: preview, revision: revision,
                            payloadDigest: payloadDigest, payload: payload, body: body,
                            mutationID: mutationID, sourceDigest: sourceDigest)
    }

    private static func sha256(_ bytes: Data) -> String {
        SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
    }

    private func attachStorage(_ row: CanonicalRow, stage: String) {
        let receipt: [String: Any] = [
            "stage": stage, "annotation_id": row.id, "annotation_uuid": row.uuid.uuidString,
            "revision": row.revision, "payload_sha256": row.payloadDigest ?? "",
            "native_body_bytes": row.body?.count ?? 0,
            "native_body_sha256": row.body.map(Self.sha256) ?? "",
            "source_sha256": row.sourceDigest ?? "", "mutation_id": row.mutationID ?? "",
            "sqlite_open_mode": "read-only", "qualification_mode": false
        ]
        guard let bytes = try? JSONSerialization.data(withJSONObject: receipt, options: [.sortedKeys]) else {
            XCTFail("Actual SQLite observation must be serializable"); return
        }
        let attachment = XCTAttachment(data: bytes, uniformTypeIdentifier: "public.json")
        attachment.name = "normal-annotation-" + stage
        attachment.lifetime = .keepAlways
        add(attachment)
        print("NORMAL_ANNOTATION_STORAGE " + String(decoding: bytes, as: UTF8.self))
    }
}

// Appended to ProductionAnnotationEditorAcceptanceTests.swift. This test uses
// the original JSON import/export UI only to transfer the saved annotation UUID.
// Every rich-body exchange and subsequent edit uses the original Anytype account,
// discovery, read, update and local CAS product flows in two independent apps.
extension ProductionAnnotationEditorAcceptanceTests {
    @MainActor
    func testOrdinaryOriginalNativeTwoAppExchangePhase() async throws {
        let environment = ProcessInfo.processInfo.environment
        try nativeRequire(environment["OTZARIA_ANYTYPE_NETWORK_UI"] == "test-owned-original-account",
                          "Require the original isolated account route")
        let directory = URL(fileURLWithPath: try XCTUnwrap(environment["OTZARIA_ANYTYPE_PAIRED_PHASE_ROOT"]),
                            isDirectory: true).standardizedFileURL
        try nativeRequire(directory.path.hasPrefix("/Users/m1/builds/")
            && directory.resolvingSymlinksInPath() == directory,
            "The pair controller must own one canonical phase evidence directory")
        let input = try XCTUnwrap(JSONSerialization.jsonObject(
            with: Data(contentsOf: directory.appendingPathComponent("input.json"))) as? [String: Any])
        try nativeRequire(input["schema"] as? String == "otzaria.original.two-full-apps.phase-input.v1",
                          "Require the exact paired UI input schema")
        let phase = try XCTUnwrap(input["phase"] as? String)
        let replica = try XCTUnwrap(input["replica"] as? String)
        try nativeRequire(["A", "B"].contains(replica), "Require a named independent app replica")
        pairedProduction = try loadPairedProduction()
        defer { pairedProduction = nil }
        var context: OrdinaryNativeExchangeContext
        var exported: URL?
        if phase == "create-and-export" {
            try nativeRequire(replica == "A", "Only the first app creates this ordinary note")
            context = try await createAndShareOrdinaryNativeNote(prefix: "Two full apps")
            exported = try await peerExportSavedAnnotation(context)
        } else {
            try nativeRequire(["import-receive-update", "receive-update", "receive-final"].contains(phase),
                              "Reject unrecognized paired UI phases")
            XCUIDevice.shared.orientation = .landscapeLeft
                try await launchPairedProductionReader()
            XCTAssertFalse(app.launchArguments.contains("-smokeBypassBootstrap"))
            XCTAssertNil(app.launchEnvironment["OTZARIA_ANYTYPE_NETWORK_UI"])
            XCTAssertNil(app.launchEnvironment["OTZARIA_ANYTYPE_PAIRED_PHASE_ROOT"])
            assertReaderHasText()
            let remote = try XCTUnwrap(input["remote"] as? [String: Any])
            if phase == "import-receive-update" {
                try nativeRequire(replica == "B", "Only the second app imports the original UUID export")
                let filename = try XCTUnwrap(input["exportFilename"] as? String)
                try await peerImportOriginalExport(filename: filename)
                try await pairedRelaunchOriginalReader()
                try await openAnnotations()
                let rows = annotationRows().allElementsBoundByIndex
                let matches = try rows.filter { row in
                    guard let identifier = Int64(row.identifier.dropFirst("original-book-annotation-".count)) else { return false }
                    return try readCanonicalRow(identifier).uuid.uuidString == remote["annotationUUID"] as? String
                }
                try nativeRequire(matches.count == 1, "Original import must produce exactly one row with the exported UUID")
                let row = try XCTUnwrap(matches.first)
                let rowID = try XCTUnwrap(Int64(row.identifier.dropFirst("original-book-annotation-".count)))
                let plain = try readCanonicalRow(rowID)
                XCTAssertNil(plain.body, "JSON transports identity and plain content; native body must come from Anytype")
                XCTAssertTrue(try nativeHistoryRecords(plain.uuid, suffix: ".native-import-history",
                    schema: "otzaria.original.annotation.native-commit.v1").isEmpty,
                    "A new app has no locally invented native-copy mapping")
                try editAnnotation(row)
                try await openExpandedEditorFromPicker()
                _ = try await expandedHost()
                tap(app.buttons["annotation-expanded-editor-save"])
                XCTAssertTrue(app.staticTexts["Note saved"].waitForExistence(timeout: 120))
                let prepared = try readCanonicalRow(rowID)
                XCTAssertEqual(prepared.uuid, plain.uuid)
                XCTAssertNotNil(prepared.body)
                tap(app.buttons["annotation-expanded-editor-close"])
                try await waitForAbsence(app.textViews["annotation-note-text"])
                context = try peerContext(remote, rowID: rowID, saved: prepared)
            } else {
                let local = try XCTUnwrap(input["local"] as? [String: Any])
                let rowID = try XCTUnwrap((local["rowID"] as? NSNumber)?.int64Value)
                let saved = try readCanonicalRow(rowID)
                try nativeRequire(saved.uuid.uuidString == local["annotationUUID"] as? String
                    && saved.body.map(Self.sha256) == local["bodySHA256"] as? String,
                    "The next phase must reopen the exact previously observed local save")
                context = try peerContext(local, rowID: rowID, saved: saved)
                if let filename = input["reimportFilename"] as? String {
                    try await peerImportOriginalExport(filename: filename)
                    XCTAssertEqual(try readCanonicalRow(rowID), saved,
                                   "Skip Duplicates must preserve the current rich version")
                    try await pairedRelaunchOriginalReader()
                }
                try await openAnnotations()
            }
            context = try await peerReceive(context, remote: remote)
            if phase != "receive-final" {
                context = try await editAndSaveOrdinaryNativeNote(context,
                    suffix: " saved-by-full-app-" + replica + "-" + UUID().uuidString)
                try await peerPublish(context)
            }
            try await coldReopenOrdinaryNativeNote(context)
        }
        let canonical = try readCanonicalRow(context.rowID)
        XCTAssertEqual(canonical, context.saved)
        let container = try ordinaryNativeContainer()
        let production = try XCTUnwrap(pairedProduction)
        let workspace = try pairedWorkspaceSelection()
        let noteSource = try pairedSavedNoteSource(context.rowID)
        var receipt: [String: Any] = [
            "schema": "otzaria.original.two-full-apps.phase-result.v1", "phase": phase, "replica": replica,
            "rowID": context.rowID, "annotationUUID": canonical.uuid.uuidString,
            "objectID": context.objectID, "firstText": context.firstText, "secondText": context.secondText,
            "preview": canonical.preview, "revision": canonical.revision,
            "bodySHA256": try XCTUnwrap(canonical.body.map(Self.sha256)),
            "payloadSHA256": canonical.payloadDigest ?? "", "container": container.path,
            "sqliteOpenMode": "read-only", "appQualificationMode": false,
            "nativeResponseRemoteDeviceAcknowledgement": false,
            "actualOrdinaryReceiveAndColdReopen": phase != "create-and-export",
            "dataProfile": "production", "productionReceiptSHA256": production.receiptSHA256,
            "productionWorkspace": workspace, "actualSavedNoteSource": noteSource,
            "targetBookID": production.receipt.target_book.book_id
        ]
        if let exported {
            receipt["exportPath"] = exported.path
            receipt["exportSHA256"] = Self.sha256(try Data(contentsOf: exported))
        }
        let bytes = try JSONSerialization.data(withJSONObject: receipt, options: [.sortedKeys, .prettyPrinted])
        try bytes.write(to: directory.appendingPathComponent("actual-ui-result.json"), options: .atomic)
        let attachment = XCTAttachment(data: bytes, uniformTypeIdentifier: "public.json")
        attachment.name = "two-full-apps-" + replica + "-" + phase
        attachment.lifetime = .keepAlways; add(attachment)
    }

    private func peerContext(_ value: [String: Any], rowID: Int64,
                             saved: CanonicalRow) throws -> OrdinaryNativeExchangeContext {
        try nativeRequire(saved.uuid.uuidString == value["annotationUUID"] as? String,
                          "The local and remote saved UUID must match")
        return .init(rowIdentifier: "original-book-annotation-" + String(rowID), rowID: rowID,
            firstText: try XCTUnwrap(value["firstText"] as? String),
            secondText: try XCTUnwrap(value["secondText"] as? String), saved: saved,
            objectID: try XCTUnwrap(value["objectID"] as? String))
    }

    @MainActor
    private func peerReceive(_ original: OrdinaryNativeExchangeContext,
                             remote: [String: Any]) async throws -> OrdinaryNativeExchangeContext {
        try nativeRequire(original.objectID == remote["objectID"] as? String,
                          "Both apps must use the same actual original native object")
        var context = original
        try await peerOpenNativeRead(context, updating: false)
        let review = app.descendants(matching: .any)["annotation-anytype-receive-review"]
        XCTAssertTrue(review.waitForExistence(timeout: 120))
        let first = try XCTUnwrap(remote["firstText"] as? String)
        let second = try XCTUnwrap(remote["secondText"] as? String)
        XCTAssertTrue(review.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", first)).firstMatch.exists)
        XCTAssertTrue(review.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", second)).firstMatch.exists,
                      "Original network discovery/read must see the other app's actual latest saved content")
        XCTAssertEqual(try readCanonicalRow(context.rowID), original.saved,
                       "Discovery and review cannot overwrite the local note")
        tap(app.buttons["annotation-anytype-receive-accept"])
        let confirm = app.buttons.matching(NSPredicate(format: "label == %@", "Use the Anytype version here"))
            .allElementsBoundByIndex.filter(\.isHittable)
        try nativeRequire(confirm.count == 1, "Require the actual local receive confirmation")
        tap(try XCTUnwrap(confirm.first))
        XCTAssertTrue(app.descendants(matching: .any)["annotation-anytype-receive-saved"].waitForExistence(timeout: 120))
        let saved = try readCanonicalRow(context.rowID)
        XCTAssertEqual(saved.id, original.saved.id); XCTAssertEqual(saved.uuid, original.saved.uuid)
        XCTAssertEqual(saved.revision, original.saved.revision + 1)
        XCTAssertNotNil(saved.body)
        XCTAssertTrue(saved.preview.contains(first)); XCTAssertTrue(saved.preview.contains(second))
        context.secondText = second; context.saved = saved
        tap(app.buttons["annotation-anytype-receive-close"])
        try await waitForAbsence(app.textViews["annotation-note-text"])
        return context
    }

    @MainActor
    private func peerPublish(_ context: OrdinaryNativeExchangeContext) async throws {
        let before = try nativeHistoryRecords(context.saved.uuid, suffix: ".native-revision-history",
            schema: "otzaria.original.annotation.revision-result.v1")
        try await peerOpenNativeRead(context, updating: true)
        let accept = app.buttons["annotation-anytype-update-accept"]
        XCTAssertTrue(accept.waitForExistence(timeout: 120)); tap(accept)
        let confirm = app.buttons.matching(NSPredicate(format: "label == %@", "Update this copy in Anytype"))
            .allElementsBoundByIndex.filter(\.isHittable)
        try nativeRequire(confirm.count == 1, "Require the actual same-object native update confirmation")
        tap(try XCTUnwrap(confirm.first))
        XCTAssertTrue(app.descendants(matching: .any)["annotation-anytype-update-verified"].waitForExistence(timeout: 120))
        _ = try verifyNewNativeHistory(context, previous: before, suffix: ".native-revision-history",
            schema: "otzaria.original.annotation.revision-result.v1")
        XCTAssertEqual(try readCanonicalRow(context.rowID), context.saved)
        tap(app.buttons["annotation-anytype-receive-close"])
        try await waitForAbsence(app.textViews["annotation-note-text"])
    }

    @MainActor
    private func peerOpenNativeRead(_ context: OrdinaryNativeExchangeContext, updating: Bool) async throws {
        try editAnnotation(app.buttons[context.rowIdentifier])
        let open = app.buttons[updating ? "annotation-anytype-update-open" : "annotation-anytype-receive-open"]
        try await waitForEnabled(open); tap(open)
        try await selectOriginalDevelopmentSpace(accountViewID: "annotation-anytype-receive-account")
        let read = app.buttons["annotation-anytype-receive-read"]
        // The independent original replica can still be receiving its real
        // catalog. Refresh only through the visible product control, bounded by
        // four native discovery attempts; never manufacture a shared mapping.
        for attempt in 0..<4 {
            let ready = await XCTWaiter.fulfillment(of: [XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "exists == true AND enabled == true"), object: read
            )], timeout: 15)
            if ready == .completed { tap(read); return }
            let refresh = app.buttons["annotation-anytype-refresh-copies"]
            guard attempt < 3, refresh.exists, refresh.isEnabled else { break }
            tap(refresh)
        }
        try nativeRequire(false, "The original remote copy did not become selectable through real product discovery")
    }

    @MainActor
    private func selectOriginalDevelopmentNetworkIfNeeded(_ account: XCUIElement) async throws {
        guard let filename = ProcessInfo.processInfo.environment["OTZARIA_ANYTYPE_NETWORK_CONFIGURATION_FILENAME"] else { return }
        try nativeRequire(filename == "otzaria-original-anysync.yaml", "Use the pinned original AnySync client configuration")
        let gear = account.buttons["original-anytype-auth-network"]
        XCTAssertTrue(gear.waitForExistence(timeout: 15)); tap(gear)
        let settings = app.descendants(matching: .any)["original-anytype-network-settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 15))
        let installed = app.buttons[filename]
        if !installed.exists {
            tap(app.buttons["original-anytype-add-network"])
            try peerChooseDocumentsInFilePicker()
            let file = app.cells.matching(NSPredicate(format: "label CONTAINS %@", "otzaria-original-anysync"))
            XCTAssertTrue(file.firstMatch.waitForExistence(timeout: 15))
            try nativeRequire(file.count == 1, "Select the actual original client YAML once through Files")
            tap(file.firstMatch)
            XCTAssertTrue(installed.waitForExistence(timeout: 15))
        }
        if !installed.isSelected { tap(installed) }
        XCTAssertTrue(installed.isSelected, "Original network storage must select the actual imported configuration")
        settings.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.02))
            .press(forDuration: 0.1, thenDragTo: settings.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)))
        try await waitForAbsence(settings)
        XCTAssertTrue(account.buttons["I already have a key"].waitForExistence(timeout: 15))
    }

    @MainActor
    private func peerOpenGlobalAnnotations() throws {
        let close = app.navigationBars["Annotations"].buttons["Close"]
        if close.exists { tap(close) }
        let tabs = app.tabBars.buttons.matching(NSPredicate(format: "label == %@", "Annotations"))
        XCTAssertTrue(tabs.firstMatch.waitForExistence(timeout: 15))
        try nativeRequire(tabs.count == 1, "Require the original global Annotations tab")
        tap(tabs.firstMatch)
        XCTAssertTrue(app.buttons["original-annotations-file-menu"].waitForExistence(timeout: 15))
    }

    @MainActor
    private func peerDocuments() throws -> URL {
        let container = try ordinaryNativeContainer()
        return container.appendingPathComponent("Documents", isDirectory: true)
    }

    @MainActor
    private func peerChooseDocumentsInFilePicker() throws {
        // These are actual Files-provider controls. No test writes a selected
        // URL, bypasses the security-scoped picker, or invokes the importer.
        let browse = app.buttons["Browse"]
        if browse.waitForExistence(timeout: 3), browse.isHittable { tap(browse) }
        let onDevice = app.buttons["On My iPad"]
        let onDeviceText = app.staticTexts["On My iPad"]
        if onDevice.waitForExistence(timeout: 5), onDevice.isHittable { tap(onDevice) }
        else if onDeviceText.exists, onDeviceText.isHittable { tap(onDeviceText) }
        let displayName = try XCTUnwrap(ProcessInfo.processInfo.environment["OTZARIA_ANYTYPE_PAIRED_APP_NAME"])
        let predicate = NSPredicate(format: "label == %@", displayName)
        let cells = app.cells.matching(predicate).allElementsBoundByIndex.filter(\.isHittable)
        let folders = cells.isEmpty
            ? app.buttons.matching(predicate).allElementsBoundByIndex.filter(\.isHittable) : cells
        try nativeRequire(folders.count == 1, "Require the original app's Files-provider Documents folder")
        tap(try XCTUnwrap(folders.first))
    }

    @MainActor
    private func peerExportSavedAnnotation(_ context: OrdinaryNativeExchangeContext) async throws -> URL {
        try peerOpenGlobalAnnotations()
        tap(app.buttons["original-annotations-file-menu"])
        tap(app.buttons["original-annotations-export-json"])
        try peerChooseDocumentsInFilePicker()
        let save = app.buttons["Export"]
        let alternate = app.buttons["Save"]
        if save.waitForExistence(timeout: 5), save.isHittable { tap(save) }
        else { try nativeRequire(alternate.exists && alternate.isHittable, "Require Files Export or Save"); tap(alternate) }
        let exported = try peerDocuments().appendingPathComponent("maktabah_annotations.json")
        let present = await XCTWaiter.fulfillment(of: [XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            FileManager.default.fileExists(atPath: exported.path)
        }, object: nil)], timeout: 30)
        XCTAssertEqual(present, .completed)
        let data = try Data(contentsOf: exported)
        let contents = String(decoding: data, as: UTF8.self)
        XCTAssertTrue(contents.contains(context.saved.uuid.uuidString), "The original export must preserve the real saved UUID")
        XCTAssertEqual(try readCanonicalRow(context.rowID), context.saved)
        return exported
    }

    @MainActor
    private func peerImportOriginalExport(filename: String) async throws {
        try nativeRequire(filename == "maktabah_annotations.json", "Only the unchanged original exporter file is admitted")
        let exported = try peerDocuments().appendingPathComponent(filename)
        let attributes = try exported.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        try nativeRequire(attributes.isRegularFile == true && attributes.isSymbolicLink != true
            && (attributes.fileSize ?? 0) > 0, "Require the exact copied original JSON export")
        try peerOpenGlobalAnnotations()
        tap(app.buttons["original-annotations-file-menu"])
        tap(app.buttons["original-annotations-import-json"])
        try peerChooseDocumentsInFilePicker()
        let document = app.cells.matching(NSPredicate(format: "label CONTAINS %@", "maktabah_annotations"))
        XCTAssertTrue(document.firstMatch.waitForExistence(timeout: 15))
        try nativeRequire(document.count == 1, "Require the one actual exported JSON file in Files")
        tap(document.firstMatch)
        let skip = app.buttons["Skip Duplicates"]
        XCTAssertTrue(skip.waitForExistence(timeout: 30)); tap(skip)
        let okay = app.alerts.buttons["OK"]
        XCTAssertTrue(okay.waitForExistence(timeout: 30))
        XCTAssertFalse(app.alerts["Import Failed"].exists)
        tap(okay)
    }
}

// Paired acceptance consumes only read-only evidence from the original full-v40
// installer. This policy never supplies a database, workspace, process or app state.
private struct OrdinaryPairedProductionReceipt: Decodable {
    struct Witness: Decodable {
        let path: String
        let bytes: Int64
        let sha256: String
    }
    struct Corpus: Decodable {
        let counts: [String: Int64]
    }
    struct TargetBook: Decodable {
        let book_id: Int64
        let title: String
    }
    let schema: String
    let udid: String
    let bundle_id: String
    let profile: String
    let release_id: Int64
    let data_container: String
    let documents_directory: String
    let data_container_metadata: Witness
    let corpus_owner_container: String
    let corpus_owner_metadata: Witness
    let installed_database: Witness
    let corpus: Corpus
    let installation_manifest: Witness
    let install_receipt: Witness
    let target_book: TargetBook
}

private enum OrdinaryPairedProductionPolicy {
    enum Rejected: Error { case invalid(String) }
    static let bundleID = "com.davidpovarsky.chavrusatext"
    static let databaseBytes: Int64 = 4_355_063_808
    static let databaseSHA256 = "8389709c1702753af6f0719ef1c98c09854450e48ebb05fe1f95486b26348b01"
    // Exact unmodified MaktabahUITestBase.launchWithTier(.production, scenario:nil).
    // smokeBackend here is the original provider-selection argument, not a scenario.
    static let launchArguments = [
        "-OtzariaDataProfile", "production", "-preferredBackend", "otzaria",
        "-smokeBackend", "otzaria", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"
    ]
    static let launchEnvironment = [
        "OTZARIA_DATA_PROFILE": "production", "SIMCTL_CHILD_OTZARIA_DATA_PROFILE": "production"
    ]

    static func require(_ condition: Bool, _ message: String) throws {
        guard condition else { throw Rejected.invalid(message) }
    }

    static func validateRunner(_ environment: [String: String]) throws {
        let forbidden: Set<String> = [
            "OTZARIA_SHARED_ROOT_OVERRIDE", "OTZARIA_PRODUCTION_DB_PATH",
            "OTZARIA_ANNOTATION_ACCEPTANCE_DATABASE", "CHAVRUSA_READER_VIEWPORT_REPORT",
            "FAITHFUL_VIEWPORT_DIRECTORY",
            "OTZARIA_NATIVE_BOOTSTRAP_ACCEPTANCE", "OTZARIA_NATIVE_BOOTSTRAP_RELEASE_ID",
            "OTZARIA_ORIGINAL_EDITOR_QUALIFICATION", "OTZARIA_ORIGINAL_EDITOR_PROCESS_RESUME"
        ]
        for (rawKey, value) in environment {
            var key = rawKey
            while true {
                if key.hasPrefix("TEST_RUNNER_") { key = String(key.dropFirst("TEST_RUNNER_".count)) }
                else if key.hasPrefix("SIMCTL_CHILD_") { key = String(key.dropFirst("SIMCTL_CHILD_".count)) }
                else { break }
            }
            try require(!forbidden.contains(key), "Paired production refuses fixture or storage overrides")
            if key == "OTZARIA_DATA_PROFILE" {
                try require(value == "production", "Paired production refuses a different data profile")
            }
        }
    }

    static func validate(_ receipt: OrdinaryPairedProductionReceipt, actualUDID: String) throws {
        try require(receipt.schema == "otzaria.original.two-full-apps.production.v1"
            && receipt.bundle_id == bundleID && receipt.profile == "production"
            && receipt.release_id == 455_390_662, "Require the original full-v40 production receipt")
        try require(UUID(uuidString: actualUDID) != nil
            && UUID(uuidString: receipt.udid) == UUID(uuidString: actualUDID),
            "Production evidence must belong to the actual XCTest Simulator")
        try require(receipt.installed_database.bytes == databaseBytes
            && receipt.installed_database.sha256 == databaseSHA256
            && receipt.corpus.counts == ["book": 8259, "line": 7_925_185, "link": 7_001_824],
            "Require the independently inspected complete original v40 corpus")
        try require(receipt.target_book.book_id == 103
            && !receipt.target_book.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && receipt.target_book.title.utf8.count <= 1024,
            "Use the exact catalog identity observed by the original production controller")
        for witness in [receipt.data_container_metadata, receipt.corpus_owner_metadata,
                        receipt.installed_database, receipt.installation_manifest, receipt.install_receipt] {
            try require(witness.bytes > 0 && witness.path.hasPrefix("/")
                && witness.sha256.utf8.count == 64
                && witness.sha256.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) },
                "Every production input must retain a bounded, actual file witness")
        }
    }

    static func validateLaunch(arguments: [String], environment: [String: String]) throws {
        try require(arguments == launchArguments && environment == launchEnvironment,
                    "Require the unchanged original production launch without fixture, namespace or app overrides")
    }
}

extension ProductionAnnotationEditorAcceptanceTests {
    private struct PairedProductionInstallation {
        let receiptURL: URL
        let receiptSHA256: String
        let receipt: OrdinaryPairedProductionReceipt
    }

    private func pairedBytes(_ url: URL, maximum: Int64) throws -> Data {
        try nativeRequire(url.isFileURL && url.standardizedFileURL == url
            && url.resolvingSymlinksInPath() == url, "Read only canonical original evidence paths")
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        try nativeRequire(values.isRegularFile == true && values.isSymbolicLink == false
            && (values.fileSize.map(Int64.init) ?? 0) > 0
            && (values.fileSize.map(Int64.init) ?? Int64.max) <= maximum,
            "Require a bounded regular original evidence file")
        return try Data(contentsOf: url)
    }

    private func pairedWitness(_ witness: OrdinaryPairedProductionReceipt.Witness,
                               expected: URL? = nil, maximum: Int64) throws -> Data {
        let url = URL(fileURLWithPath: witness.path)
        if let expected {
            try nativeRequire(url == expected, "The evidence witness must name the actual original owner path")
        }
        let bytes = try pairedBytes(url, maximum: maximum)
        try nativeRequire(Int64(bytes.count) == witness.bytes && Self.sha256(bytes) == witness.sha256,
                          "Original production evidence bytes changed")
        return bytes
    }

    private func loadPairedProduction() throws -> PairedProductionInstallation {
        let environment = ProcessInfo.processInfo.environment
        try OrdinaryPairedProductionPolicy.validateRunner(environment)
        let path = try XCTUnwrap(environment["OTZARIA_ORDINARY_PRODUCTION_RECEIPT"])
        let digest = try XCTUnwrap(environment["OTZARIA_ORDINARY_PRODUCTION_RECEIPT_SHA256"])
        let url = URL(fileURLWithPath: path)
        try nativeRequire(path.hasPrefix("/Users/m1/builds/") && url.path == path,
                          "Use the controller's canonical owned production evidence")
        let bytes = try pairedBytes(url, maximum: 1_048_576)
        try nativeRequire(Self.sha256(bytes) == digest, "The exact production receipt hash is required")
        let receipt = try JSONDecoder().decode(OrdinaryPairedProductionReceipt.self, from: bytes)
        try OrdinaryPairedProductionPolicy.validate(receipt,
            actualUDID: try XCTUnwrap(environment["SIMULATOR_UDID"]))
        let installation = PairedProductionInstallation(receiptURL: url, receiptSHA256: digest, receipt: receipt)
        _ = try verifyPairedProduction(installation)
        try verifyPairedProductionTarget(installation)
        return installation
    }

    private func pairedMCMOwners(in parent: URL, identifier: String) throws -> [URL] {
        try nativeRequire(parent.standardizedFileURL == parent && parent.resolvingSymlinksInPath() == parent,
                          "MCM discovery stays within the actual owned Simulator")
        let children = try FileManager.default.contentsOfDirectory(at: parent,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        try nativeRequire(children.count <= 256, "Bound original MCM container discovery")
        return try children.compactMap { child in
            let values = try child.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            guard values.isDirectory == true && values.isSymbolicLink == false
                && UUID(uuidString: child.lastPathComponent) != nil else { return nil }
            let metadata = child.appendingPathComponent(".com.apple.mobile_container_manager.metadata.plist")
            guard let bytes = try? pairedBytes(metadata, maximum: 65_536),
                  let object = try? PropertyListSerialization.propertyList(from: bytes, format: nil),
                  let value = object as? [String: Any],
                  value["MCMMetadataIdentifier"] as? String == identifier else { return nil }
            return child
        }
    }

    @discardableResult
    private func verifyPairedProduction(_ installation: PairedProductionInstallation) throws -> URL {
        let receipt = installation.receipt
        let environment = ProcessInfo.processInfo.environment
        try OrdinaryPairedProductionPolicy.validateRunner(environment)
        try OrdinaryPairedProductionPolicy.validate(receipt,
            actualUDID: try XCTUnwrap(environment["SIMULATOR_UDID"]))
        try nativeRequire(Self.sha256(try pairedBytes(installation.receiptURL, maximum: 1_048_576))
            == installation.receiptSHA256, "The retained controller receipt cannot be replaced")
        let container = URL(fileURLWithPath: receipt.data_container, isDirectory: true)
        let components = container.pathComponents
        try nativeRequire(container.path == receipt.data_container && container.standardizedFileURL == container
            && container.resolvingSymlinksInPath() == container
            && UUID(uuidString: container.lastPathComponent) != nil
            && components.count >= 7
            && Array(components.suffix(7)).enumerated().allSatisfy { index, value in
                let expected = ["Devices", receipt.udid, "data", "Containers", "Data", "Application", container.lastPathComponent]
                return index == 1 ? value.lowercased() == expected[index].lowercased() : value == expected[index]
            }, "Require the exact real app data container of this Simulator")
        let parent = container.deletingLastPathComponent()
        let appOwners = try pairedMCMOwners(in: parent, identifier: OrdinaryPairedProductionPolicy.bundleID)
        try nativeRequire(appOwners == [container], "The actual MCM app owner must be unique and match this receipt")
        let metadataName = ".com.apple.mobile_container_manager.metadata.plist"
        _ = try pairedWitness(receipt.data_container_metadata,
            expected: container.appendingPathComponent(metadataName), maximum: 65_536)
        let documents = container.appendingPathComponent("Documents", isDirectory: true)
        try nativeRequire(URL(fileURLWithPath: receipt.documents_directory, isDirectory: true) == documents,
                          "Documents must belong to the same actual original app")

        let simulatorData = (0..<4).reduce(container) { value, _ in value.deletingLastPathComponent() }
        let groupParent = simulatorData.appendingPathComponent("Containers/Shared/AppGroup", isDirectory: true)
        let groups = FileManager.default.fileExists(atPath: groupParent.path)
            ? try pairedMCMOwners(in: groupParent, identifier: "group.com.davidpovarsky.itorah") : []
        try nativeRequire(groups.count <= 1, "The original production App Group owner cannot be ambiguous")
        let corpusOwner = groups.first ?? container
        try nativeRequire(URL(fileURLWithPath: receipt.corpus_owner_container, isDirectory: true) == corpusOwner,
                          "The corpus must belong to the original current App Group or genuine app fallback")
        _ = try pairedWitness(receipt.corpus_owner_metadata,
            expected: corpusOwner.appendingPathComponent(metadataName), maximum: 65_536)
        let root = groups.isEmpty
            ? container.appendingPathComponent("Library/Application Support/Maktabah-Debug", isDirectory: true)
            : corpusOwner
        let database = root.appendingPathComponent("Otzaria/seforim.db")
        try nativeRequire(URL(fileURLWithPath: receipt.installed_database.path) == database
            && database.standardizedFileURL == database && database.resolvingSymlinksInPath() == database,
            "Read the original installed corpus path; no database override or other Simulator")
        let resource = try database.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        try nativeRequire(resource.isRegularFile == true && resource.isSymbolicLink == false
            && resource.fileSize.map(Int64.init) == OrdinaryPairedProductionPolicy.databaseBytes,
            "The independently hashed full production corpus must remain present")
        let manifest = try pairedWitness(receipt.installation_manifest,
            expected: database.deletingLastPathComponent().appendingPathComponent("seforim-installation.json"),
            maximum: 1_048_576)
        let value = try XCTUnwrap(JSONSerialization.jsonObject(with: manifest) as? [String: Any])
        try nativeRequire(value["releaseTag"] as? String == "v40-20261123094345"
            && (value["releaseID"] as? NSNumber)?.int64Value == 455_390_662
            && (value["databaseFileSize"] as? NSNumber)?.int64Value == OrdinaryPairedProductionPolicy.databaseBytes
            && (value["profileID"] as? String ?? "production") == "production",
            "The unchanged original installed manifest must identify full production v40")
        _ = try pairedWitness(receipt.install_receipt, maximum: 8_388_608)
        return container
    }

    private func verifyPairedProductionTarget(_ installation: PairedProductionInstallation) throws {
        var connection: OpaquePointer?
        try nativeRequire(sqlite3_open_v2(installation.receipt.installed_database.path, &connection,
            SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK,
            "Read the original production catalog without creating or modifying it")
        let database = try XCTUnwrap(connection)
        defer { sqlite3_close(database) }
        try nativeRequire(sqlite3_db_readonly(database, "main") == 1, "Catalog inspection must be read-only")
        var statement: OpaquePointer?
        try nativeRequire(sqlite3_prepare_v2(database, "SELECT title FROM book WHERE id = ?", -1, &statement, nil) == SQLITE_OK,
                          "The original production book table must be available")
        let query = try XCTUnwrap(statement)
        defer { sqlite3_finalize(query) }
        try nativeRequire(sqlite3_bind_int64(query, 1, installation.receipt.target_book.book_id) == SQLITE_OK
            && sqlite3_step(query) == SQLITE_ROW, "The exact production catalog book must exist")
        let title = String(cString: try XCTUnwrap(sqlite3_column_text(query, 0)))
        try nativeRequire(title == installation.receipt.target_book.title && sqlite3_step(query) == SQLITE_DONE,
                          "The source-bound catalog identity must be unique and unchanged")
    }

    @MainActor
    private func ordinaryNativeContainer() throws -> URL {
        if let pairedProduction { return try verifyPairedProduction(pairedProduction) }
        let sidecar = try workspaceSidecarURL()
        return (0..<6).reduce(sidecar) { value, _ in value.deletingLastPathComponent() }
    }

    @MainActor
    private func validatePairedProductionLaunch() throws {
        try OrdinaryPairedProductionPolicy.validateLaunch(arguments: app.launchArguments,
                                                           environment: app.launchEnvironment)
        try nativeRequire(app.state == .runningForeground, "The actual original production app must be foreground")
        _ = try verifyPairedProduction(try XCTUnwrap(pairedProduction))
    }

    @MainActor
    private func pairedOpenLibraryTab() throws {
        let library = findTabButton(hebrew: "ספר", english: "Library")
        try nativeRequire(library.waitForExistence(timeout: 30) && library.isHittable,
                          "Open the actual original Library tab")
        tap(library)
    }

    @MainActor
    private func launchPairedProductionReader() async throws {
        let installation = try XCTUnwrap(pairedProduction)
        _ = try verifyPairedProduction(installation)
        launchWithTier(.production, scenario: nil, backend: "otzaria", language: "en", locale: "en_US")
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        try validatePairedProductionLaunch()
        try pairedOpenLibraryTab()
        let launcher = readerLibraryPaletteLauncher()
        tap(launcher)
        let palette = app.descendants(matching: .any)["reader-library-command-palette"]
        try nativeRequire(palette.waitForExistence(timeout: 30), "Open the actual original Library palette")
        let input = palette.textFields.firstMatch
        try nativeRequire(input.waitForExistence(timeout: 20) && input.isHittable,
                          "The actual original Library query field must be reachable")
        tap(input)
        input.typeKey("a", modifierFlags: .command)
        input.typeText(installation.receipt.target_book.title)
        XCTAssertEqual(input.value as? String, installation.receipt.target_book.title)
        let results = palette.buttons.matching(NSPredicate(format: "label == %@", installation.receipt.target_book.title))
        try nativeRequire(results.firstMatch.waitForExistence(timeout: 60)
            && results.count == 1 && results.firstMatch.isHittable,
            "Require the unique original result for the real SQL title")
        tap(results.firstMatch)
        try await waitForAbsence(palette)
        try pairedRequireReaderSource()
        _ = try pairedWorkspaceSelection()
    }

    @MainActor
    private func pairedRequireReaderSource() throws {
        let installation = try XCTUnwrap(pairedProduction)
        assertReaderHasText()
        let pieces = app.staticTexts["reader-current-locator"].label.components(separatedBy: "|")
        try nativeRequire(pieces.count == 3 && pieces[0] == "otzaria"
            && pieces[1] == "book:" + String(installation.receipt.target_book.book_id)
            && pieces[2].hasPrefix("line:") && Int64(pieces[2].dropFirst(5)).map { $0 >= 0 } == true,
            "The original native reader must display the exact production book")
        XCTAssertEqual(app.staticTexts["reader-header-title"].label, installation.receipt.target_book.title)
        try verifyPairedProductionTarget(installation)
    }

    private struct PairedWorkspaceSelection: Decodable {
        struct Session: Decodable { let id: UUID; let backendLocator: Locator?; let locator: Locator? }
        struct Locator: Decodable { let backend: String; let workKey: String }
        struct Tab: Decodable { let backend: String; let session: Session }
        struct Group: Decodable { let id: UUID; let profileID: UUID; let activeTabID: UUID?; let tabs: [Tab] }
        struct Scene: Decodable { let profileID: UUID; let groupID: UUID; let activeTabIDsByGroup: [UUID: UUID]? }
        let groups: [Group]
        let scenes: [String: Scene]
        let lastActiveSceneID: String?
    }

    @MainActor
    private func pairedWorkspaceSelection() throws -> [String: String] {
        let container = try ordinaryNativeContainer()
        let path = container.appendingPathComponent("Library/Application Support/ChavrusaText/StudyWorkspace/workspace-v1.json")
        let bytes = try pairedBytes(path, maximum: 8_388_608)
        let workspace = try JSONDecoder().decode(PairedWorkspaceSelection.self, from: bytes)
        let scene = try XCTUnwrap(workspace.scenes[try XCTUnwrap(workspace.lastActiveSceneID)])
        let groups = workspace.groups.filter { $0.id == scene.groupID && $0.profileID == scene.profileID }
        try nativeRequire(groups.count == 1, "The original production Workspace must select one real profile and group")
        let group = try XCTUnwrap(groups.first)
        let active = try XCTUnwrap(scene.activeTabIDsByGroup?[group.id] ?? group.activeTabID)
        let tabs = group.tabs.filter { $0.session.id == active && $0.backend == "otzaria" }
        try nativeRequire(tabs.count == 1, "The original production Workspace must select the real Otzaria document")
        let session = try XCTUnwrap(tabs.first).session
        let locators = [session.backendLocator, session.locator].compactMap { $0 }
        try nativeRequire(!locators.isEmpty && locators.allSatisfy {
            $0.backend == "otzaria" && $0.workKey == "book:103"
        }, "The actual production Workspace must bind the selected catalog book")
        return ["path": path.path, "profile": scene.profileID.uuidString,
                "group": group.id.uuidString, "document": active.uuidString, "workKey": "book:103"]
    }

    @MainActor
    private func pairedRelaunchOriginalReader() async throws {
        let before = try pairedWorkspaceSelection()
        let arguments = app.launchArguments, environment = app.launchEnvironment
        app.terminate()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 15))
        _ = try verifyPairedProduction(try XCTUnwrap(pairedProduction))
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        XCTAssertEqual(app.launchArguments, arguments); XCTAssertEqual(app.launchEnvironment, environment)
        try validatePairedProductionLaunch()
        // Reveal the restored original document, without a new book/open command.
        try pairedOpenLibraryTab()
        try pairedRequireReaderSource()
        XCTAssertEqual(try pairedWorkspaceSelection(), before,
                       "Cold reopening must retain the actual production profile, group and document")
    }

    @MainActor
    private func pairedSavedNoteSource(_ rowID: Int64) throws -> [String: Any] {
        let container = try ordinaryNativeContainer()
        let path = container.appendingPathComponent("Library/Application Support/Maktabah-Debug/Annotations.sqlite")
        var connection: OpaquePointer?
        try nativeRequire(sqlite3_open_v2(path.path, &connection, SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK,
                          "Read only the actual original annotation store")
        let database = try XCTUnwrap(connection)
        defer { sqlite3_close(database) }
        try nativeRequire(sqlite3_db_readonly(database, "main") == 1, "Annotation source inspection is read-only")
        var statement: OpaquePointer?
        try nativeRequire(sqlite3_prepare_v2(database, "SELECT backendLocator FROM annotations WHERE id = ?",
            -1, &statement, nil) == SQLITE_OK, "Observe the actual saved annotation source")
        let query = try XCTUnwrap(statement)
        defer { sqlite3_finalize(query) }
        try nativeRequire(sqlite3_bind_int64(query, 1, rowID) == SQLITE_OK && sqlite3_step(query) == SQLITE_ROW,
                          "The exact original saved row must exist")
        let bytes = Data(String(cString: try XCTUnwrap(sqlite3_column_text(query, 0))).utf8)
        let locator = try XCTUnwrap(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        try nativeRequire(sqlite3_step(query) == SQLITE_DONE && locator["backend"] as? String == "otzaria"
            && locator["workKey"] as? String == "book:103", "The actual saved note must retain the selected production source")
        return locator
    }
}
