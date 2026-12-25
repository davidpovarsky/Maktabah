import XCTest

extension XCUIApplication {
    var chatWindow: XCUIElement { otherElements["hanlin-native-sheet"] }

    /// The chat window has no close button; it closes the way a reader closes it.
    @MainActor
    func pullDownChatWindow() {
        let top = chatWindow.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0)).withOffset(CGVector(dx: 0, dy: 8))
        let bottom = coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.99))
        top.press(forDuration: 0.05, thenDragTo: bottom, withVelocity: .fast, thenHoldForDuration: 0)
    }
}

/// The original SwiftUI Form exposes both a labelled row and its native switch.
/// Act on the single contained switch; the row's centre is a label hit target.
@MainActor
private func originalCurrentBookConsentSwitch(in row: XCUIElement,
                                              file: StaticString = #filePath,
                                              line: UInt = #line) throws -> XCUIElement {
    let controls = row.descendants(matching: .switch)
    guard row.identifier == "otzaria-hanlin-allow-current-book",
          row.elementType == .switch, controls.count == 1 else {
        XCTFail("Expected the one original switch inside the exact book-consent row", file: file, line: line)
        throw NSError(domain: "HanlinNativeConsent", code: 3)
    }
    let control = controls.element(boundBy: 0)
    guard !control.frame.isEmpty, row.frame.contains(control.frame),
          let rowValue = row.value as? String, ["0", "1"].contains(rowValue),
          control.value as? String == rowValue else {
        XCTFail("The original consent switch must belong to and agree with its row", file: file, line: line)
        throw NSError(domain: "HanlinNativeConsent", code: 4)
    }
    return control
}

/// Book access is on by default and the user's choice is remembered between
/// launches, so a case that starts from "off" must set it.
@MainActor
private func originalTurnOffCurrentBookAccess(_ row: XCUIElement, in app: XCUIApplication) throws {
    guard row.value as? String != "0" else { return }
    let form = app.descendants(matching: .any)["otzaria-hanlin-connection-form"].firstMatch
    let control = try originalCurrentBookConsentSwitch(in: row)
    for _ in 0..<4 where !control.isHittable { form.swipeUp() }
    control.tap()
    XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(
        predicate: NSPredicate(format: "value == %@", "0"), object: row)], timeout: 10), .completed)
    let model = app.textFields["otzaria-hanlin-model"]
    for _ in 0..<4 where !model.isHittable { form.swipeDown() }
}

/// Actual app bootstrap, native scene presentation and durable history UI.
/// The explicit unused credential configures the original SDK without sending
/// a model request. Provider and source-opening acceptance are separate gates.
final class HanlinConsumerAcceptanceTests: FaithfulReaderUIBase {
    @MainActor
    private func launchOriginalApplication() {
        _ = launchWithTier(.realUI, backend: "sefaria", extraArgs: [
            "-preferredBackend", "sefaria", "-lastSelectedTab", "0",
            "-ChavrusaTextFaithfulReaderUIEnabled", "YES",
            "-studyWorkspaceTestingNamespace", workspaceNamespace
        ], language: "en", locale: "en_US")
        XCTAssertFalse(app.launchArguments.contains("-smokeBypassBootstrap"))
    }

    @MainActor
    private func tapOwned(_ element: XCUIElement, timeout: TimeInterval = 30,
                          file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: timeout), file: file, line: line)
        XCTAssertTrue(element.isHittable, "The original native control must receive this action", file: file, line: line)
        element.tap()
    }

    @MainActor
    private func openOriginalChat() {
        let launch = app.buttons["otzaria-hanlin-global-launch"]
        tapOwned(launch, timeout: 90)
        XCTAssertTrue(app.chatWindow.waitForExistence(timeout: 20))
    }

    @MainActor
    private func closeOriginalChat() {
        app.pullDownChatWindow()
        let dismissed = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"),
            object: app.chatWindow)
        XCTAssertEqual(XCTWaiter.wait(for: [dismissed], timeout: 20), .completed)
        XCTAssertTrue(app.buttons["otzaria-hanlin-global-launch"].isHittable)
    }

    @MainActor
    private func processIdentity() throws -> String {
        let first = app.debugDescription.split(separator: "\n").first.map(String.init) ?? ""
        let marker = try XCTUnwrap(first.range(of: "pid: "))
        let identifier = String(first[marker.upperBound...].prefix(while: { $0.isNumber }))
        XCTAssertFalse(identifier.isEmpty)
        return identifier
    }

    @MainActor
    private func retainEvidence(_ name: String) {
        let tree = XCTAttachment(string: app.debugDescription)
        tree.name = name + "-hierarchy"; tree.lifetime = .keepAlways; add(tree)
        let screen = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screen.name = name + "-screen"; screen.lifetime = .keepAlways; add(screen)
    }

    @MainActor
    func testOriginalChatDraftReopensAcrossNativeDismissAndAppRestart() throws {
        launchOriginalApplication()
        let firstPID = try processIdentity()
        openOriginalChat()
        let model = app.textFields["otzaria-hanlin-model"]
        tapOwned(model); model.typeText("unused-native-history-proof")
        let key = app.secureTextFields["otzaria-hanlin-api-key"]
        tapOwned(key); key.typeText("ui-no-network-credential")
        tapOwned(app.buttons["otzaria-hanlin-connect"])

        let draft = "טיוטה שנכתבה בחלון הלימוד\nNative multiline history survives restart"
        let editor = app.textViews["otzaria-hanlin-composer"]
        tapOwned(editor)
        editor.typeText(draft)
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == %@", draft), object: editor)], timeout: 15), .completed,
            "The original editor must preserve every RTL and newline character")
        retainEvidence("hanlin-original-draft-before-dismiss")
        closeOriginalChat()

        openOriginalChat()
        tapOwned(app.buttons["otzaria-hanlin-history"])
        let history = app.descendants(matching: .any)["otzaria-hanlin-history-list"].firstMatch
        XCTAssertTrue(history.waitForExistence(timeout: 15))
        let rows = history.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "otzaria-hanlin-saved-"))
        XCTAssertEqual(rows.count, 1, "Opening the picker must not create another empty conversation")
        let saved = rows.firstMatch
        let identifier = saved.identifier
        XCTAssertNotNil(UUID(uuidString: String(identifier.dropFirst("otzaria-hanlin-saved-".count))))
        XCTAssertTrue(saved.label.contains("טיוטה שנכתבה בחלון הלימוד"))
        tapOwned(saved)
        XCTAssertTrue(editor.waitForExistence(timeout: 20))
        XCTAssertEqual(editor.value as? String, draft)
        XCTAssertTrue(app.buttons["otzaria-hanlin-reconnect"].exists,
            "Reopening history must not restore the discarded model credential")
        XCTAssertTrue(app.buttons["otzaria-hanlin-send"].exists)
        XCTAssertFalse(app.buttons["otzaria-hanlin-send"].isEnabled)
        closeOriginalChat()

        app.terminate()
        launchOriginalApplication()
        XCTAssertNotEqual(try processIdentity(), firstPID, "A fresh target process must restore the saved draft")
        openOriginalChat()
        tapOwned(app.buttons["otzaria-hanlin-history"])
        let restoredRow = app.buttons[identifier]
        tapOwned(restoredRow)
        XCTAssertTrue(editor.waitForExistence(timeout: 20))
        XCTAssertEqual(editor.value as? String, draft)
        XCTAssertTrue(app.buttons["otzaria-hanlin-reconnect"].exists)
        XCTAssertTrue(app.buttons["otzaria-hanlin-send"].exists)
        XCTAssertFalse(app.buttons["otzaria-hanlin-send"].isEnabled)
        retainEvidence("hanlin-original-draft-after-process-restart")
        closeOriginalChat()
    }
}


/// Uses the existing real-bootstrap reader and its original persisted workspace.
/// This is a native presentation/return proof; it sends no provider request.
final class HanlinReaderConsumerAcceptanceTests: R27NativeUIBase {
    private struct WorkspaceSnapshot: Decodable {
        struct Document: Decodable, Equatable {
            struct Session: Decodable, Equatable { let id: UUID; let bookId: Int }
            let backend: String
            let session: Session
        }
        struct Group: Decodable {
            let id: UUID; let profileID: UUID
            let activeTabID: UUID?; let tabs: [Document]
        }
        struct Scene: Decodable {
            let profileID: UUID; let groupID: UUID
            let activeTabIDsByGroup: [UUID: UUID]?
        }
        struct Owner: Equatable {
            let sceneID: String; let profileID: UUID; let groupID: UUID
            let activeTabID: UUID; let tabs: [Document]
        }
        let groups: [Group]; let scenes: [String: Scene]
        let lastActiveSceneID: String?

        func currentOwner() throws -> Owner {
            let sceneID = try XCTUnwrap(lastActiveSceneID)
            let scene = try XCTUnwrap(scenes[sceneID])
            let group = try XCTUnwrap(groups.first { $0.id == scene.groupID && $0.profileID == scene.profileID })
            let activeTabID = try XCTUnwrap(scene.activeTabIDsByGroup?[group.id] ?? group.activeTabID)
            XCTAssertTrue(group.tabs.contains { $0.session.id == activeTabID })
            return Owner(sceneID: sceneID, profileID: scene.profileID, groupID: scene.groupID,
                         activeTabID: activeTabID, tabs: group.tabs)
        }
    }

    @MainActor
    private func originalWorkspaceOwner() throws -> WorkspaceSnapshot.Owner {
        try JSONDecoder().decode(WorkspaceSnapshot.self, from: Data(contentsOf: workspaceSidecarURL())).currentOwner()
    }

    @MainActor
    func testOriginalReaderChatReturnsToSameNativeWorkspace() throws {
        XCTAssertTrue(isPad, "This original reader toolbar case requires the declared iPad owner")
        XCUIDevice.shared.orientation = .landscapeLeft
        launchReader(backend: "otzaria", language: "en")
        let originalLocator = try assertTarget(backend: "otzaria")
        let originalTitle = app.staticTexts["reader-header-title"].label
        let originalText = try XCTUnwrap(app.textViews["reader-text"].value as? String)
        XCTAssertFalse(originalText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        let originalOwner = try originalWorkspaceOwner()
        capture("hanlin-reader-original-before-chat")

        let launch = app.buttons["otzaria-hanlin-reader-launch"]
        XCTAssertTrue(launch.waitForExistence(timeout: 20))
        XCTAssertTrue(launch.isHittable)
        launch.tap()
        let close = app.chatWindow
        XCTAssertTrue(close.waitForExistence(timeout: 20))
        XCTAssertEqual(app.otherElements.matching(identifier: "hanlin-native-sheet").count, 1,
                       "The native reader must present one original scene-owned chat")
        XCTAssertTrue(app.textFields["otzaria-hanlin-model"].waitForExistence(timeout: 20),
                      "The real reader entry must expose the explicit original model configuration")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(
            format: "label == %@",
            "This conversation uses your messages and permitted catalog metadata. Book selections are not shared."
        )).element.exists, "Opening the reader chat must say what it shares")
        // Its value is the remembered choice; OtzariaHanlinBookAccessTests checks the default.
        XCTAssertTrue(app.switches["otzaria-hanlin-allow-current-book"].exists,
                      "The user must be able to turn off reading the open book")
        capture("hanlin-reader-original-chat-presented")

        XCTAssertTrue(close.isHittable)
        close.tap()
        let dismissed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: close)
        XCTAssertEqual(XCTWaiter.wait(for: [dismissed], timeout: 20), .completed)
        XCTAssertEqual(try assertTarget(backend: "otzaria"), originalLocator)
        XCTAssertEqual(app.staticTexts["reader-header-title"].label, originalTitle)
        let returnedText = try XCTUnwrap(app.textViews["reader-text"].value as? String)
        XCTAssertTrue(returnedText.utf8.elementsEqual(originalText.utf8),
                      "Dismissal must retain the exact original book text, including its Unicode representation")
        XCTAssertEqual(try originalWorkspaceOwner(), originalOwner,
                       "The original scene, profile, group, selected tab and all document identities must remain unchanged")
        XCTAssertTrue(app.buttons["otzaria-hanlin-reader-launch"].isHittable)
        capture("hanlin-reader-original-after-chat-dismissal")
    }
    /// Reproduces the failed live consent interaction without creating a
    /// connection or supplying credentials, so native AX/screens can be kept.
    @MainActor
    func testOriginalIPadCurrentWorkConsentToggleWithoutConnection() throws {
        XCTAssertTrue(isPad)
        XCUIDevice.shared.orientation = .landscapeLeft
        launchReader(backend: "otzaria", language: "en")
        let originalLocator = try assertTarget(backend: "otzaria")
        let originalOwner = try originalWorkspaceOwner()
        let originalText = try XCTUnwrap(app.textViews["reader-text"].value as? String)
        let expectedTitle = try XCTUnwrap(ProcessInfo.processInfo.environment["R27_EXPECTED_OTZARIA_BOOK_TITLE"])
        func tapNative(_ element: XCUIElement) {
            XCTAssertTrue(element.waitForExistence(timeout: 30))
            XCTAssertTrue(element.isEnabled)
            XCTAssertTrue(element.isHittable, "Use the actual native control")
            element.tap()
        }

        tapNative(app.buttons["otzaria-hanlin-reader-launch"])
        let consent = app.switches["otzaria-hanlin-allow-current-book"]
        XCTAssertTrue(consent.waitForExistence(timeout: 30))
        try originalTurnOffCurrentBookAccess(consent, in: app)
        XCTAssertEqual(app.staticTexts["otzaria-hanlin-consent-book-title"].label, expectedTitle)
        let form = app.descendants(matching: .any)["otzaria-hanlin-connection-form"].firstMatch
        XCTAssertTrue(form.waitForExistence(timeout: 20))
        let nativeConsent = try originalCurrentBookConsentSwitch(in: consent)
        for _ in 0..<4 where !nativeConsent.isHittable { form.swipeUp() }
        capture("hanlin-consent-no-connection-before-native-tap")
        tapNative(nativeConsent)
        let enabled = XCTWaiter.wait(for: [XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == %@", "1"), object: consent
        )], timeout: 10)
        capture("hanlin-consent-no-connection-after-native-tap")
        XCTAssertEqual(enabled, .completed, "One actual consent switch tap must turn access ON")

        tapNative(nativeConsent)
        let disabled = XCTWaiter.wait(for: [XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == %@", "0"), object: consent
        )], timeout: 10)
        capture("hanlin-consent-no-connection-after-native-revoke")
        XCTAssertEqual(disabled, .completed, "A second actual tap must turn the offer OFF")
        XCTAssertFalse(app.buttons["otzaria-hanlin-end-book-access"].exists,
                       "An unconnected offer must not create a source access session")
        let close = app.chatWindow
        app.pullDownChatWindow()
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"), object: close
        )], timeout: 20), .completed)
        XCTAssertEqual(try assertTarget(backend: "otzaria"), originalLocator)
        XCTAssertTrue(try XCTUnwrap(app.textViews["reader-text"].value as? String).utf8.elementsEqual(originalText.utf8))
        XCTAssertEqual(try originalWorkspaceOwner(), originalOwner)
    }

    @MainActor
    func testOriginalIPadFreshCurrentWorkReadConnectionWithoutSending() throws {
        continueAfterFailure = false
        executionTimeAllowance = 600
        XCTAssertTrue(isPad, "This diagnostic requires the original declared iPad")
        let environment = ProcessInfo.processInfo.environment
        XCTAssertNil(environment["OTZARIA_HANLIN_LIVE_PROVIDER_CASE"])
        XCTAssertNil(environment["OTZARIA_HANLIN_LIVE_NONCE"])
        XCUIDevice.shared.orientation = .landscapeLeft
        launchReader(backend: "otzaria", language: "en")
        XCTAssertFalse(app.launchArguments.contains("-smokeBypassBootstrap"))
        let originalLocator = try assertTarget(backend: "otzaria")
        let originalOwner = try originalWorkspaceOwner()
        let originalText = try XCTUnwrap(app.textViews["reader-text"].value as? String)
        let expectedTitle = try XCTUnwrap(environment["R27_EXPECTED_OTZARIA_BOOK_TITLE"])
        func tapNative(_ element: XCUIElement) {
            XCTAssertTrue(element.waitForExistence(timeout: 30))
            XCTAssertTrue(element.isEnabled)
            XCTAssertTrue(element.isHittable, "Use the actual native control")
            element.tap()
        }

        tapNative(app.buttons["otzaria-hanlin-reader-launch"])
        let consent = app.switches["otzaria-hanlin-allow-current-book"]
        XCTAssertTrue(consent.waitForExistence(timeout: 30))
        try originalTurnOffCurrentBookAccess(consent, in: app)
        XCTAssertEqual(app.staticTexts["otzaria-hanlin-consent-book-title"].label, expectedTitle)
        let endpoint = "https://generativelanguage.googleapis.com/v1beta/openai/"
        let service = app.textFields["otzaria-hanlin-service-address"]
        tapNative(service)
        service.typeKey("a", modifierFlags: .command)
        service.typeText(endpoint)
        XCTAssertEqual(service.value as? String, endpoint)
        let model = app.textFields["otzaria-hanlin-model"]
        tapNative(model)
        model.typeText("unused-native-fresh-read-proof")
        XCTAssertEqual(model.value as? String, "unused-native-fresh-read-proof")
        let key = app.secureTextFields["otzaria-hanlin-api-key"]
        tapNative(key)
        key.typeText("ui-no-send-credential")
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 10))
        let hideKeyboard = keyboard.buttons.matching(NSPredicate(format: "label == %@", "Hide keyboard"))
        XCTAssertEqual(hideKeyboard.count, 1)
        capture("hanlin-fresh-read-no-send-before-native-keyboard-dismiss")
        tapNative(hideKeyboard.element(boundBy: 0))
        let keyboardDismissed = XCTWaiter.wait(for: [XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"), object: keyboard
        )], timeout: 10)
        capture("hanlin-fresh-read-no-send-after-native-keyboard-dismiss")
        XCTAssertEqual(keyboardDismissed, .completed,
                       "The actual system keyboard must dismiss before current-book consent")
        let form = app.descendants(matching: .any)["otzaria-hanlin-connection-form"].firstMatch
        XCTAssertTrue(form.waitForExistence(timeout: 20))
        let nativeConsent = try originalCurrentBookConsentSwitch(in: consent)
        for _ in 0..<4 where !nativeConsent.isHittable { form.swipeUp() }
        XCTAssertTrue(nativeConsent.isEnabled)
        XCTAssertTrue(nativeConsent.isHittable, "Drag the actual native switch")
        XCTAssertEqual(nativeConsent.value as? String, "0")
        XCTAssertGreaterThan(nativeConsent.frame.width, nativeConsent.frame.height)
        capture("hanlin-fresh-read-no-send-before-native-consent-drag")
        // The retained native hierarchy and screenshot show the OFF thumb
        // on the left in this English/LTR form. Use one ordinary thumb drag
        // within that original control, without retrying or setting consent.
        let thumb = nativeConsent.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.5))
        let enabledSide = nativeConsent.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.5))
        thumb.press(forDuration: 0.1, thenDragTo: enabledSide)
        let consentEnabled = XCTWaiter.wait(for: [XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == %@", "1"), object: consent
        )], timeout: 10)
        capture("hanlin-fresh-read-no-send-after-native-consent-drag")
        XCTAssertEqual(consentEnabled, .completed,
                       "The original native gesture must enable the book-consent switch")
        XCTAssertEqual(consent.value as? String, "1")
        XCTAssertEqual(nativeConsent.value as? String, "1")
        XCTAssertEqual(service.value as? String, endpoint)
        XCTAssertEqual(model.value as? String, "unused-native-fresh-read-proof")
        let connect = app.buttons["otzaria-hanlin-connect"]
        for _ in 0..<4 where !connect.isHittable { form.swipeDown() }
        capture("hanlin-fresh-read-no-send-before-original-connect")
        tapNative(connect)

        let revoke = app.buttons["otzaria-hanlin-end-book-access"]
        let accessAppeared = revoke.waitForExistence(timeout: 30)
        capture("hanlin-fresh-read-no-send-after-original-dismiss-reopen")
        XCTAssertTrue(accessAppeared, "The original native dismissal must issue the source-qualified read session")
        XCTAssertEqual(app.otherElements.matching(identifier: "hanlin-native-sheet").count, 1)
        XCTAssertTrue(app.textViews["otzaria-hanlin-composer"].waitForExistence(timeout: 30))
        XCTAssertFalse(app.buttons["otzaria-hanlin-send"].isEnabled,
                       "The untouched fresh conversation has no message to send")
        XCTAssertFalse(app.buttons["otzaria-hanlin-stop"].exists)
        app.pullDownChatWindow()
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"),
            object: app.chatWindow
        )], timeout: 30), .completed)
        XCTAssertEqual(try assertTarget(backend: "otzaria"), originalLocator)
        XCTAssertTrue(try XCTUnwrap(app.textViews["reader-text"].value as? String).utf8.elementsEqual(originalText.utf8))
        XCTAssertEqual(try originalWorkspaceOwner(), originalOwner)
        capture("hanlin-fresh-read-no-send-returned-to-original-reader")
    }

    @MainActor
    private func exerciseCurrentWorkReadConsent() throws {
        if isPad { XCUIDevice.shared.orientation = .landscapeLeft }
        launchReader(backend: "otzaria", language: "en")
        let originalLocator = try assertTarget(backend: "otzaria")
        let originalText = try XCTUnwrap(app.textViews["reader-text"].value as? String)
        let originalOwner = try originalWorkspaceOwner()
        let expectedTitle = try XCTUnwrap(ProcessInfo.processInfo.environment["R27_EXPECTED_OTZARIA_BOOK_TITLE"])
        let launchID = "otzaria-hanlin-reader-launch"
        func tap(_ element: XCUIElement) {
            XCTAssertTrue(element.waitForExistence(timeout: 30))
            XCTAssertTrue(element.isHittable, "Use the real native control")
            element.tap()
        }
        func openChatFromOriginalReader() throws {
            let direct = app.buttons.matching(identifier: launchID)
            let overflow = app.navigationBars.buttons.matching(identifier: "TopOverflowBarButtonItem")
            func visible(_ query: XCUIElementQuery) -> [XCUIElement] {
                query.allElementsBoundByIndex.filter {
                    $0.exists && $0.isHittable && !$0.frame.isEmpty
                        && app.frame.intersection($0.frame).width > 1
                        && app.frame.intersection($0.frame).height > 1
                }
            }
            let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                MainActor.assumeIsolated { !visible(direct).isEmpty || !visible(overflow).isEmpty }
            }, object: nil)
            XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 30), .completed)
            var actions = visible(direct)
            if actions.isEmpty {
                let nativeOverflow = visible(overflow)
                guard nativeOverflow.count == 1 else {
                    XCTFail("Expected one original reader toolbar overflow")
                    throw NSError(domain: "HanlinNativeConsent", code: 1)
                }
                nativeOverflow[0].tap()
                // UIKit may surface an original toolbar action by its source
                // label inside the menu. This fallback exists only after the
                // exact native overflow was opened, with a unique hittable item.
                let menuAction = app.buttons.matching(NSPredicate(
                    format: "identifier == %@ OR label == %@", launchID, "Study chat"))
                let appeared = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                    MainActor.assumeIsolated { !visible(menuAction).isEmpty }
                }, object: nil)
                XCTAssertEqual(XCTWaiter.wait(for: [appeared], timeout: 10), .completed)
                actions = visible(menuAction)
            }
            guard actions.count == 1 else {
                XCTFail("Expected one original reader Study chat action")
                throw NSError(domain: "HanlinNativeConsent", code: 2)
            }
            actions[0].tap()
        }

        func closeChat() {
            let close = app.chatWindow
            app.pullDownChatWindow()
            XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "exists == false"), object: close)], timeout: 30), .completed)
        }
        func fillConnection() {
            let model = app.textFields["otzaria-hanlin-model"]
            tap(model); model.typeText("unused-native-consent-proof")
            let key = app.secureTextFields["otzaria-hanlin-api-key"]
            tap(key); key.typeText("ui-no-send-credential")
        }
        func requireDraft(_ editor: XCUIElement, _ draft: String) {
            XCTAssertTrue(editor.waitForExistence(timeout: 30))
            XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "value == %@", draft), object: editor)], timeout: 20), .completed)
        }

        try openChatFromOriginalReader()
        let consent = app.switches["otzaria-hanlin-allow-current-book"]
        XCTAssertTrue(consent.waitForExistence(timeout: 20))
        try originalTurnOffCurrentBookAccess(consent, in: app)
        XCTAssertEqual(app.staticTexts["otzaria-hanlin-consent-book-title"].label, expectedTitle)
        fillConnection()
        tap(app.buttons["otzaria-hanlin-connect"])
        let editor = app.textViews["otzaria-hanlin-composer"]
        let draft = "טיוטה נשמרת במתן ובביטול הרשאה\nOriginal current-work consent draft"
        tap(editor); editor.typeText(draft); requireDraft(editor, draft)
        XCTAssertFalse(app.buttons["otzaria-hanlin-end-book-access"].exists)
        closeChat()

        // Reopen the exact saved SDK conversation through its existing history UI.
        try openChatFromOriginalReader()
        tap(app.buttons["otzaria-hanlin-history"])
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "otzaria-hanlin-saved-"))
        XCTAssertEqual(rows.count, 1)
        let savedID = rows.firstMatch.identifier
        tap(rows.firstMatch)
        requireDraft(editor, draft)
        tap(app.buttons["otzaria-hanlin-reconnect"])
        XCTAssertTrue(consent.waitForExistence(timeout: 20))
        XCTAssertEqual(consent.value as? String, "0", "A remembered off must survive reopening the conversation")
        let form = app.descendants(matching: .any)["otzaria-hanlin-connection-form"].firstMatch
        XCTAssertTrue(form.waitForExistence(timeout: 20))
        let nativeConsent = try originalCurrentBookConsentSwitch(in: consent)
        for _ in 0..<4 where !nativeConsent.isHittable { form.swipeUp() }
        tap(nativeConsent)
        XCTAssertEqual(consent.value as? String, "1")
        let model = app.textFields["otzaria-hanlin-model"]
        for _ in 0..<4 where !model.isHittable { form.swipeDown() }
        fillConnection()
        tap(app.buttons["otzaria-hanlin-connect"])

        // No test action invokes Send. This uses the real local SDK constructor;
        // network silence is not instrumented or claimed by this UI case.
        let revoke = app.buttons["otzaria-hanlin-end-book-access"]
        XCTAssertTrue(revoke.waitForExistence(timeout: 30),
                      "A grant must be issued only through the actual old sheet dismissal and new source-qualified session")
        requireDraft(editor, draft)
        XCTAssertEqual(app.otherElements.matching(identifier: "hanlin-native-sheet").count, 1)
        let send = app.buttons["otzaria-hanlin-send"]
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "enabled == true"), object: send)], timeout: 30), .completed,
            "The original SDK must configure the exact carried connection without a fake success flag")
        capture("hanlin-current-work-consent-after-original-dismiss-reopen")

        tap(revoke)
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"), object: revoke)], timeout: 30), .completed)
        requireDraft(editor, draft)
        XCTAssertTrue(app.buttons["otzaria-hanlin-reconnect"].waitForExistence(timeout: 20))
        XCTAssertFalse(send.isEnabled, "Revocation must discard the model connection and require explicit reconnection")
        tap(app.buttons["otzaria-hanlin-history"])
        XCTAssertEqual(rows.count, 1)
        XCTAssertEqual(rows.firstMatch.identifier, savedID, "Grant/revoke must preserve the exact saved conversation UUID")
        capture("hanlin-current-work-consent-revoked-same-saved-conversation")
        closeChat()
        XCTAssertEqual(try assertTarget(backend: "otzaria"), originalLocator)
        XCTAssertTrue(try XCTUnwrap(app.textViews["reader-text"].value as? String).utf8.elementsEqual(originalText.utf8))
        XCTAssertEqual(try originalWorkspaceOwner(), originalOwner)
    }

    @MainActor
    func testOriginalIPadCurrentWorkReadConsentReopensAndRevokesWithoutSending() throws {
        XCTAssertTrue(isPad, "Select this case only on the declared iPad destination")
        try exerciseCurrentWorkReadConsent()
    }

    @MainActor
    func testOriginalPhoneCurrentWorkReadConsentReopensAndRevokesWithoutSending() throws {
        XCTAssertFalse(isPad, "Select this case only on the declared phone destination")
        try exerciseCurrentWorkReadConsent()
    }

}

/// Explicit live-account selector, excluded from Native116 and Release114.
/// The runner stages a one-use private input; XCTest never receives the key.
final class HanlinLiveProviderAcceptanceTests: R27NativeUIBase {
    private struct Workspace: Decodable {
        struct Document: Decodable, Equatable {
            struct Session: Decodable, Equatable { let id: UUID; let bookId: Int }
            let backend: String; let session: Session
        }
        struct Group: Decodable {
            let id: UUID; let profileID: UUID; let activeTabID: UUID?; let tabs: [Document]
        }
        struct Scene: Decodable {
            let profileID: UUID; let groupID: UUID; let activeTabIDsByGroup: [UUID: UUID]?
        }
        struct Owner: Equatable {
            let sceneID: String; let profileID: UUID; let groupID: UUID
            let activeTabID: UUID; let tabs: [Document]
        }
        let groups: [Group]; let scenes: [String: Scene]; let lastActiveSceneID: String?
        func owner() throws -> Owner {
            let id = try XCTUnwrap(lastActiveSceneID)
            let scene = try XCTUnwrap(scenes[id])
            let group = try XCTUnwrap(groups.first { $0.id == scene.groupID && $0.profileID == scene.profileID })
            let tab = try XCTUnwrap(scene.activeTabIDsByGroup?[group.id] ?? group.activeTabID)
            XCTAssertTrue(group.tabs.contains { $0.session.id == tab })
            return .init(sceneID: id, profileID: scene.profileID, groupID: group.id, activeTabID: tab, tabs: group.tabs)
        }
    }

    @MainActor
    private func ownedContainer() throws -> URL {
        // Resolve the actual UUID sidecar, including an XCTest reinstall.
        var value = try workspaceSidecarURL()
        for _ in 0..<6 { value.deleteLastPathComponent() }
        return value
    }

    private nonisolated static func readerReceiptLines(_ log: URL) throws -> Set<String> {
        guard FileManager.default.fileExists(atPath: log.path) else { return [] }
        return Set(try String(contentsOf: log, encoding: .utf8).split(separator: "\n").map(String.init)
            .filter { $0.contains("[NativeNavigationReceipt]") && $0.contains("destination=native.reader ") })
    }

    @MainActor
    private func savedConversation(prompt: String) throws -> (url: URL, value: [String: Any]) {
        let root = try ownedContainer().appendingPathComponent("Library/Application Support/ChavrusaText/HanlinConversations/v1")
        let files = try XCTUnwrap(FileManager.default.enumerator(at: root,
            includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey], options: [.skipsHiddenFiles]))
        var matches: [(url: URL, value: [String: Any])] = []
        var count = 0
        for case let file as URL in files where file.pathExtension == "json" {
            count += 1
            XCTAssertLessThanOrEqual(count, 256, "Only the bounded fresh Simulator conversation store may be inspected")
            let attributes = try file.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
            guard attributes.isRegularFile == true else { continue }
            XCTAssertLessThanOrEqual(try XCTUnwrap(attributes.fileSize), 8 * 1024 * 1024)
            let value = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
            guard let history = value["history"] as? [String: Any],
                  let messages = history["messages"] as? [[String: Any]],
                  messages.contains(where: { ($0["role"] as? String) == "user" && ($0["content"] as? String) == prompt }) else { continue }
            matches.append((file, value))
        }
        XCTAssertEqual(matches.count, 1,
            "Exactly one original saved conversation must contain the submitted composer value (inspected \(count) records)")
        return try XCTUnwrap(matches.first)
    }

    @MainActor
    func testOriginalLiveProviderUsesCanonicalCoreAndRevokesReadConsent() throws {
        let environment = ProcessInfo.processInfo.environment
        try XCTSkipUnless(environment["OTZARIA_HANLIN_LIVE_PROVIDER_CASE"] == "1",
            "This separate live-account selector requires the explicit owned private-input route")
        continueAfterFailure = false
        executionTimeAllowance = 600
        XCTAssertTrue(isPad, "The separate live selector declares the original 11-inch iPad")
        let nonce = try XCTUnwrap(environment["OTZARIA_HANLIN_LIVE_NONCE"])
        XCTAssertNotNil(UUID(uuidString: nonce))
        let workKey = try XCTUnwrap(environment["R27_EXPECTED_OTZARIA_WORK_KEY"])
        let title = try XCTUnwrap(environment["R27_EXPECTED_OTZARIA_BOOK_TITLE"])
        let query = try XCTUnwrap(environment["OTZARIA_HANLIN_LIVE_QUERY"])
        let section = try XCTUnwrap(environment["OTZARIA_HANLIN_LIVE_SECTION"])
        let model = try XCTUnwrap(environment["OTZARIA_HANLIN_LIVE_MODEL"])
        XCTAssertLessThanOrEqual(model.utf8.count, 128)
        XCTAssertNotNil(model.range(of: #"\Agemini-[a-z0-9][a-z0-9._-]*\z"#, options: .regularExpression))
        XCTAssertFalse(query.isEmpty)
        XCTAssertNotNil(Int64(section), "CI must independently derive the original current fixture line")
        XCUIDevice.shared.orientation = .landscapeLeft
        launchWithTier(.realUI, scenario: "reader", backend: "otzaria", extraArgs: [
            "-preferredBackend", "otzaria", "-smokeBackend", "otzaria",
            "-ChavrusaTextFaithfulReaderUIEnabled", "YES", "-studyWorkspaceTestingNamespace", workspaceNamespace
        ], language: "en", locale: "en_US", extraEnvironment: [
            "OTZARIA_HANLIN_LIVE_PROVIDER_CASE": "1", "OTZARIA_HANLIN_LIVE_NONCE": nonce
        ])
        XCTAssertFalse(app.launchArguments.contains("-smokeBypassBootstrap"))
        dismissAlertsIfNeeded()
        let originalLocator = try assertTarget(backend: "otzaria")
        XCTAssertEqual(originalLocator, "otzaria|" + workKey + "|line:" + section,
            "The live source must resolve the independently selected current fixture line")
        let originalText = try XCTUnwrap(app.textViews["reader-text"].value as? String)
        func owner() throws -> Workspace.Owner {
            try JSONDecoder().decode(Workspace.self, from: Data(contentsOf: workspaceSidecarURL())).owner()
        }
        let originalOwner = try owner()
        func press(_ element: XCUIElement, timeout: TimeInterval = 30) {
            XCTAssertTrue(element.waitForExistence(timeout: timeout))
            XCTAssertTrue(element.isHittable, "The actual native control must perform this action")
            element.tap()
        }
        press(app.buttons["otzaria-hanlin-reader-launch"])
        let consent = app.switches["otzaria-hanlin-allow-current-book"]
        XCTAssertTrue(consent.waitForExistence(timeout: 30))
        try originalTurnOffCurrentBookAccess(consent, in: app)
        XCTAssertEqual(app.staticTexts["otzaria-hanlin-consent-book-title"].label, title)
        XCTAssertEqual(app.textFields["otzaria-hanlin-service-address"].value as? String,
                       "https://generativelanguage.googleapis.com/v1beta/openai/")
        XCTAssertEqual(app.textFields["otzaria-hanlin-model"].value as? String, model)
        // Never inspect, attach, type or assert the SecureField's credential value.
        let form = app.descendants(matching: .any)["otzaria-hanlin-connection-form"].firstMatch
        let nativeConsent = try originalCurrentBookConsentSwitch(in: consent)
        for _ in 0..<4 where !nativeConsent.isHittable { form.swipeUp() }
        press(nativeConsent)
        let enabled = XCTWaiter.wait(for: [XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == %@", "1"), object: consent
        )], timeout: 10)
        if enabled != .completed {
            // This is a post-timeout observation of only the two original
            // switches, not a full settings hierarchy or failed-instant proof.
            var states: [[String: Any]] = []
            for (role, element) in [("row", consent), ("child", nativeConsent)] {
                let started = ProcessInfo.processInfo.systemUptime
                let exists = element.exists
                var state: [String: Any] = [
                    "role": role, "exists": exists, "sampleStartedUptime": started,
                ]
                if exists {
                    state["liveHittable"] = element.isHittable
                    if let snapshot = try? element.snapshot() {
                        let frame = snapshot.frame
                        let components = [Double(frame.origin.x), Double(frame.origin.y),
                                          Double(frame.size.width), Double(frame.size.height)]
                        state["snapshotAvailable"] = true
                        state["isSwitch"] = snapshot.elementType == .switch
                        state["enabled"] = snapshot.isEnabled
                        state["frameXYWH"] = components.map { String($0) }
                        state["finiteFrame"] = components.allSatisfy { $0.isFinite }
                        let value = snapshot.value as? String
                        state["binaryValue"] = value == "0" ? "0" : value == "1" ? "1" : "UNAVAILABLE"
                        if role == "row" {
                            state["originalRowIdentifierMatches"] =
                                snapshot.identifier == "otzaria-hanlin-allow-current-book"
                        }
                    } else {
                        state["snapshotAvailable"] = false
                    }
                }
                state["sampleEndedUptime"] = ProcessInfo.processInfo.systemUptime
                states.append(state)
            }
            let report: [String: Any] = [
                "schemaVersion": 1, "phase": "post-consent-wait-timeout",
                "waitCompleted": false, "waitSeconds": 10, "states": states,
            ]
            if let data = try? JSONSerialization.data(withJSONObject: report, options: [.sortedKeys]),
               data.count <= 4096 {
                print("OTZARIA_HANLIN_CONSENT_FAILURE " + String(decoding: data, as: UTF8.self))
                let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.json")
                attachment.name = "hanlin-live-consent-scoped-state"
                attachment.lifetime = .keepAlways
                add(attachment)
            } else {
                print("OTZARIA_HANLIN_CONSENT_FAILURE UNAVAILABLE")
            }
        }
        XCTAssertEqual(enabled, .completed, "One actual consent switch tap must turn access ON")
        XCTAssertEqual(consent.value as? String, "1")
        let connect = app.buttons["otzaria-hanlin-connect"]
        for _ in 0..<4 where !connect.isHittable { form.swipeDown() }
        press(connect)
        let revoke = app.buttons["otzaria-hanlin-end-book-access"]
        XCTAssertTrue(revoke.waitForExistence(timeout: 30), "The original native dismissal must issue the source-qualified read session")
        XCTAssertEqual(app.otherElements.matching(identifier: "hanlin-native-sheet").count, 1)

        let work: [String: Any] = ["backend": "otzaria", "workKey": workKey]
        let searchArguments: [String: Any] = ["backend": "otzaria", "text": query,
            "scopeWorkRefs": [work], "limit": 1, "offset": 0, "matchMode": "exact"]
        let referenceArguments: [String: Any] = ["backend": "otzaria", "workRef": work, "section": section]
        func json(_ value: Any) throws -> String {
            String(decoding: try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys]), as: UTF8.self)
        }
        let marker = "OTZARIA_LIVE_" + nonce
        let prompt = try "Call otzaria_search_query exactly once with this JSON: " + json(searchArguments)
            + ". After its actual result, call otzaria_catalog_resolve_reference exactly once with this JSON: "
            + json(referenceArguments) + ". Use only these two advertised tools. Never invent a tool result. "
            + "After both real tools succeed reply with exactly " + marker + " as plain text; do not emit OpenUI."
        let editor = app.textViews["otzaria-hanlin-composer"]
        press(editor); editor.typeText(prompt)
        let submittedPrompt = try XCTUnwrap(editor.value as? String)
        XCTAssertTrue(submittedPrompt.contains(marker),
                       "The actual native composer must contain the live challenge before it is sent")
        let send = app.buttons["otzaria-hanlin-send"]
        XCTAssertTrue(send.isEnabled)
        press(send)
        let links = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "otzaria-hanlin-source-"))
        XCTAssertTrue(links.firstMatch.waitForExistence(timeout: 180),
            "Only the original Host result callback may create the native source receipt")
        let completed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"),
            object: app.buttons["otzaria-hanlin-stop"])
        XCTAssertEqual(XCTWaiter.wait(for: [completed], timeout: 90), .completed)
        XCTAssertEqual(links.count, 1)
        let openSource = links.firstMatch
        let reachableSource = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "hittable == true AND enabled == true"), object: openSource)
        XCTAssertEqual(XCTWaiter.wait(for: [reachableSource], timeout: 15), .completed,
                       "The completed answer must expose its original source action")
        let sourceID = try XCTUnwrap(UUID(uuidString: String(openSource.identifier.dropFirst("otzaria-hanlin-source-".count))))
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", marker))
            .firstMatch.waitForExistence(timeout: 30), "The actual live continuation must reach the original transcript")

        let savedRecord = try savedConversation(prompt: submittedPrompt)
        let saved = savedRecord.value
        let conversationID = try XCTUnwrap(saved["conversationID"] as? String)
        let history = try XCTUnwrap(saved["history"] as? [String: Any])
        let messages = try XCTUnwrap(history["messages"] as? [[String: Any]])
        XCTAssertEqual(messages.count, 2)
        let assistant = try XCTUnwrap(messages.first { ($0["role"] as? String) == "assistant" })
        XCTAssertEqual(assistant["content"] as? String, marker)
        let savedSources = try XCTUnwrap(history["sources"] as? [[String: Any]])
        XCTAssertEqual(savedSources.count, 1)
        let savedSource = try XCTUnwrap(savedSources.first)
        XCTAssertEqual(UUID(uuidString: try XCTUnwrap(savedSource["id"] as? String)), sourceID)
        XCTAssertEqual(savedSource["messageID"] as? String, assistant["id"] as? String)
        let destination = try XCTUnwrap(URL(string: try XCTUnwrap(savedSource["destination"] as? String)))
        XCTAssertEqual(destination.scheme, "maayanot")
        XCTAssertEqual(destination.host, "action")
        XCTAssertNil(destination.user); XCTAssertNil(destination.password); XCTAssertNil(destination.fragment)
        let activities = try XCTUnwrap(history["activities"] as? [[String: Any]])
        XCTAssertEqual(activities.count, 2, "Exactly the two requested original Core tools must run")
        func receipt(_ alias: String, action: String, arguments: [String: Any]) throws -> [String: Any] {
            let rows = activities.filter { ($0["name"] as? String) == alias }
            XCTAssertEqual(rows.count, 1)
            let activity = try XCTUnwrap(rows.first)
            XCTAssertEqual(activity["status"] as? String, "Completed")
            XCTAssertEqual(activity["isActive"] as? Bool, false)
            let actualArguments = try XCTUnwrap(activity["arguments"] as? String)
            let decodedArguments = try JSONSerialization.jsonObject(with: Data(actualArguments.utf8))
            XCTAssertEqual(try json(decodedArguments), try json(arguments))
            let raw = try XCTUnwrap(activity["result"] as? String)
            let result = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any])
            XCTAssertEqual(result["action"] as? String, action)
            XCTAssertEqual(result["status"] as? String, "completed")
            XCTAssertEqual(result["backend"] as? String, "otzaria")
            return result
        }
        let search = try receipt("otzaria_search_query", action: "search.query", arguments: searchArguments)
        let resolved = try receipt("otzaria_catalog_resolve_reference", action: "catalog.resolveReference", arguments: referenceArguments)
        let hits = try XCTUnwrap((search["data"] as? [String: Any])?["hits"] as? [[String: Any]])
        XCTAssertEqual(hits.count, 1, "A real hit from the permitted fixture book must reach the original transcript")
        let hitLocator = try XCTUnwrap(hits.first?["locator"] as? [String: Any])
        XCTAssertEqual(hitLocator["backend"] as? String, "otzaria")
        XCTAssertEqual(hitLocator["workKey"] as? String, workKey)
        XCTAssertEqual(UUID(uuidString: try XCTUnwrap(resolved["requestId"] as? String)), sourceID,
            "The visible native source button must bind the actual canonical Core result")
        let resolvedLocator = try XCTUnwrap((resolved["data"] as? [String: Any])?["locator"] as? [String: Any])
        XCTAssertEqual(resolvedLocator["backend"] as? String, "otzaria")
        XCTAssertEqual(resolvedLocator["workKey"] as? String, workKey)

        let draft = "UNSENT_LIVE_" + nonce
        press(editor); editor.typeText(draft)
        press(revoke)
        XCTAssertTrue(app.buttons["otzaria-hanlin-reconnect"].waitForExistence(timeout: 30))
        XCTAssertFalse(revoke.exists)
        XCTAssertEqual(editor.value as? String, draft)
        XCTAssertFalse(send.isEnabled, "Native revocation must discard the original model connection")
        // Consent revocation must retain this exact original persisted conversation,
        // so follow its actual store URL and validate the complete transcript again.
        let afterBytes = try Data(contentsOf: savedRecord.url)
        XCTAssertLessThanOrEqual(afterBytes.count, 8 * 1024 * 1024)
        let after = try XCTUnwrap(JSONSerialization.jsonObject(with: afterBytes) as? [String: Any])
        XCTAssertEqual(after["conversationID"] as? String, conversationID)
        let afterHistory = try XCTUnwrap(after["history"] as? [String: Any])
        let afterMessages = try XCTUnwrap(afterHistory["messages"] as? [[String: Any]])
        XCTAssertEqual(afterMessages.count, messages.count, "The original saved message count changed after revocation")
        XCTAssertEqual(afterMessages.map { $0["id"] as? String }, messages.map { $0["id"] as? String },
                       "The original message identities changed after revocation")
        let afterContentMatches = try json(afterMessages) == json(messages)
        XCTAssertTrue(afterContentMatches, "The original persisted transcript bytes changed after revocation")
        XCTAssertEqual(afterHistory["draft"] as? String, draft)
        XCTAssertEqual(try json(try XCTUnwrap(afterHistory["activities"])), try json(activities))
        XCTAssertEqual(try json(try XCTUnwrap(afterHistory["sources"])), try json(savedSources))
        let readerLog = try ownedContainer().appendingPathComponent("Library/Caches/OtzariaLogs/otzaria-reader.log")
        let beforeNavigation = try Self.readerReceiptLines(readerLog)
        XCTAssertEqual(links.count, 1)
        XCTAssertEqual(UUID(uuidString: String(links.firstMatch.identifier.dropFirst("otzaria-hanlin-source-".count))), sourceID)
        let reachableAfterRevocation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "hittable == true AND enabled == true"), object: openSource)
        XCTAssertEqual(XCTWaiter.wait(for: [reachableAfterRevocation], timeout: 15), .completed,
                       "The saved source must remain reachable after native consent revocation")
        press(openSource)
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"),
            object: app.chatWindow)], timeout: 30), .completed)
        let acknowledged = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            guard let actual = try? Self.readerReceiptLines(readerLog) else { return false }
            return beforeNavigation.isSubset(of: actual) && actual.subtracting(beforeNavigation).count == 1
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [acknowledged], timeout: 30), .completed,
            "Open source must reach the original native Reader acknowledgement after actual chat dismissal")
        let navigationLine = try XCTUnwrap(Self.readerReceiptLines(readerLog).subtracting(beforeNavigation).first)
        let parts = navigationLine.split(separator: " ", maxSplits: 2)
        XCTAssertEqual(parts.count, 3)
        XCTAssertEqual(parts[1], "[NativeNavigationReceipt]")
        var fields: [String: String] = [:]
        for part in parts[2].split(separator: " ") {
            let pair = part.split(separator: "=", maxSplits: 1)
            XCTAssertEqual(pair.count, 2)
            XCTAssertNil(fields[String(pair[0])])
            fields[String(pair[0])] = String(pair[1])
        }
        XCTAssertEqual(Set(fields.keys), ["request", "scene", "backend", "generation", "epoch", "revision", "destination", "presentation"])
        XCTAssertNotNil(fields["request"].flatMap(UUID.init(uuidString:)))
        XCTAssertEqual(fields["scene"], originalOwner.sceneID)
        XCTAssertEqual(fields["backend"], "otzaria")
        XCTAssertEqual(fields["destination"], "native.reader")
        XCTAssertEqual(fields["presentation"], "currentTab")
        XCTAssertEqual(fields["epoch"], "none")
        XCTAssertNotNil(fields["generation"].flatMap(UInt64.init))
        let revisions = try XCTUnwrap(fields["revision"]).components(separatedBy: "->")
        XCTAssertEqual(revisions.count, 2)
        XCTAssertGreaterThan(try XCTUnwrap(UInt64(revisions[1])), try XCTUnwrap(UInt64(revisions[0])))
        XCTAssertEqual(try assertTarget(backend: "otzaria"), originalLocator)
        XCTAssertTrue(try XCTUnwrap(app.textViews["reader-text"].value as? String).utf8.elementsEqual(originalText.utf8))
        XCTAssertEqual(try owner(), originalOwner, "The live read and native revocation must preserve the exact source/workspace owner")
        let proof: [String: Any] = ["status": "NATIVE_ASSERTIONS_COMPLETED", "nonce": nonce,
            "conversationID": conversationID, "workKey": workKey, "query": query, "section": section, "model": model,
            "visibleSourceResultID": sourceID.uuidString, "searchResult": search, "referenceResult": resolved,
            "nativeReaderReceipt": navigationLine,
            "nativeConsentGranted": true, "nativeConsentRevoked": true, "workspacePreserved": true,
            "credentialTypedOrExported": false]
        let file = try ownedContainer().appendingPathComponent("Documents/otzaria-hanlin-live-" + nonce + ".json")
        try JSONSerialization.data(withJSONObject: proof, options: [.sortedKeys]).write(to: file, options: .atomic)
        print("OTZARIA_HANLIN_LIVE_COMPLETED=" + nonce)
    }

    /// Explicit, separately admitted live selector. The original private input
    /// fills only the real connection form; both replies come from the provider.
    @MainActor
    func testOriginalLiveProviderContinuesOpenUIAndPreservesUnsentDraftCapabilities() throws {
        let environment = ProcessInfo.processInfo.environment
        continueAfterFailure = false
        executionTimeAllowance = 600
        XCTAssertEqual(environment["OTZARIA_HANLIN_LIVE_PROVIDER_CASE"], "1",
            "This selector requires the owned original private-input route")
        XCTAssertEqual(environment["OTZARIA_HANLIN_LIVE_CONTINUATION_CASE"], "1",
            "The release owner must explicitly admit this separate continuation selector")
        XCTAssertNil(environment["HANLIN_COMPOSER_CAPABILITY_UI_FIXTURES"])
        XCTAssertTrue(isPad, "This selector declares one original 11-inch iPad run")
        let nonce = try XCTUnwrap(environment["OTZARIA_HANLIN_LIVE_NONCE"])
        XCTAssertEqual(try XCTUnwrap(UUID(uuidString: nonce)).uuidString, nonce)
        let workKey = try XCTUnwrap(environment["R27_EXPECTED_OTZARIA_WORK_KEY"])
        let title = try XCTUnwrap(environment["R27_EXPECTED_OTZARIA_BOOK_TITLE"])
        let section = try XCTUnwrap(environment["OTZARIA_HANLIN_LIVE_SECTION"])
        XCTAssertNotNil(Int64(section), "The admitted runner derives this line from the original fixture database")
        let model = try XCTUnwrap(environment["OTZARIA_HANLIN_LIVE_MODEL"])
        XCTAssertLessThanOrEqual(model.utf8.count, 128)
        XCTAssertNotNil(model.range(of: #"\Agemini-[a-z0-9][a-z0-9._-]*\z"#, options: .regularExpression))
        XCUIDevice.shared.orientation = .landscapeLeft
        launchWithTier(.realUI, scenario: "reader", backend: "otzaria", extraArgs: [
            "-preferredBackend", "otzaria", "-smokeBackend", "otzaria",
            "-ChavrusaTextFaithfulReaderUIEnabled", "YES", "-studyWorkspaceTestingNamespace", workspaceNamespace
        ], language: "en", locale: "en_US", extraEnvironment: [
            "OTZARIA_HANLIN_LIVE_PROVIDER_CASE": "1", "OTZARIA_HANLIN_LIVE_NONCE": nonce
        ])
        XCTAssertFalse(app.launchArguments.contains("-smokeBypassBootstrap"))
        XCTAssertNil(app.launchEnvironment["HANLIN_COMPOSER_CAPABILITY_UI_FIXTURES"])
        dismissAlertsIfNeeded()
        let originalLocator = try assertTarget(backend: "otzaria")
        XCTAssertEqual(originalLocator, "otzaria|" + workKey + "|line:" + section)
        let originalOwner = try JSONDecoder().decode(Workspace.self,
            from: Data(contentsOf: workspaceSidecarURL())).owner()
        let container = try ownedContainer()
        let readerLog = container.appendingPathComponent("Library/Caches/OtzariaLogs/otzaria-reader.log")
        let originalReaderReceipts = try Self.readerReceiptLines(readerLog)

        func press(_ element: XCUIElement, timeout: TimeInterval = 30) {
            XCTAssertTrue(element.waitForExistence(timeout: timeout))
            XCTAssertTrue(element.isEnabled)
            XCTAssertTrue(element.isHittable, "Only the actual original native control may perform this action")
            element.tap()
        }
        func json(_ value: Any) throws -> String {
            String(decoding: try JSONSerialization.data(withJSONObject: value,
                options: [.sortedKeys, .fragmentsAllowed]), as: UTF8.self)
        }
        func readRecord(_ url: URL) throws -> [String: Any] {
            let attributes = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
            XCTAssertEqual(attributes.isRegularFile, true)
            XCTAssertLessThanOrEqual(try XCTUnwrap(attributes.fileSize), 8 * 1024 * 1024)
            return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        }
        func snapshot(_ name: String) {
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = name; attachment.lifetime = .keepAlways
            add(attachment)
        }

        press(app.buttons["otzaria-hanlin-reader-launch"])
        let consent = app.switches["otzaria-hanlin-allow-current-book"]
        XCTAssertTrue(consent.waitForExistence(timeout: 30))
        try originalTurnOffCurrentBookAccess(consent, in: app)
        XCTAssertEqual(app.staticTexts["otzaria-hanlin-consent-book-title"].label, title)
        XCTAssertEqual(app.textFields["otzaria-hanlin-service-address"].value as? String,
            "https://generativelanguage.googleapis.com/v1beta/openai/")
        XCTAssertEqual(app.textFields["otzaria-hanlin-model"].value as? String, model)
        // The credential is consumed by the original form. Never inspect the
        // SecureField or read/type/export the private provider input here.
        XCTAssertFalse(FileManager.default.fileExists(atPath: container
            .appendingPathComponent("Library/Application Support/OtzariaHanlinLiveProviderAcceptance/provider.json").path))
        press(app.buttons["otzaria-hanlin-connect"])
        let editor = app.textViews["otzaria-hanlin-composer"]
        XCTAssertTrue(editor.waitForExistence(timeout: 30))
        XCTAssertFalse(app.buttons["otzaria-hanlin-end-book-access"].exists,
            "This metadata-only conversation does not acquire current-book reading permission")
        XCTAssertEqual(app.otherElements.matching(identifier: "hanlin-native-sheet").count, 1)

        let work: [String: Any] = ["backend": "otzaria", "workKey": workKey]
        let referenceArguments: [String: Any] = ["backend": "otzaria", "workRef": work, "section": section]
        let argumentsJSON = try json(referenceArguments)
        let readyMarker = "OTZARIA_CONTINUATION_READY_" + nonce
        let completedMarker = "OTZARIA_CONTINUATION_DONE_" + nonce
        let buttonLabel = "Continue " + nonce
        let question = "For continuation challenge " + nonce
            + ", resolve the current reference again: call otzaria_catalog_resolve_reference exactly once with "
            + argumentsJSON + ". Use no other tools. After its actual successful result, reply with exactly "
            + completedMarker + " as plain text and nothing else."
        // This is the original documented positional OpenUI grammar and its
        // original raw action branch, exactly as advertised by this host. The
        // provider must return it; the test never injects a rendered response.
        let program = try "root = Stack([TextContent(" + json(readyMarker) + "), TextContent(" + json(question)
            + "), Button(" + json(buttonLabel) + ", {type: \"continue_conversation\", params: {message: "
            + json(question) + "}})], \"column\")"
        let expectedOpenUI = "```openui-lang renderTarget=swiftui\n" + program + "\n```"
        let prompt = "Call otzaria_catalog_resolve_reference exactly once with " + argumentsJSON
            + ". Use no other tools and never invent a tool result. After its actual successful result, return exactly "
            + "the following complete OpenUI block, without a preamble or extra text. Its follow-up is only for a later "
            + "user button activation; do not execute that follow-up now.\n" + expectedOpenUI
        press(editor); editor.typeText(prompt)
        let submittedPrompt = try XCTUnwrap(editor.value as? String)
        XCTAssertEqual(submittedPrompt, prompt)
        let send = app.buttons["otzaria-hanlin-send"]
        press(send)
        let blocks = app.descendants(matching: .any).matching(identifier: "hanlin-openui-swiftui-0")
        let block = blocks.firstMatch
        XCTAssertTrue(block.waitForExistence(timeout: 180),
            "The actual provider must produce a completed original SwiftUI OpenUI block")
        let followUp = block.buttons.matching(NSPredicate(format: "label == %@", buttonLabel)).firstMatch
        XCTAssertTrue(followUp.waitForExistence(timeout: 30))
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"), object: app.buttons["otzaria-hanlin-stop"]
        )], timeout: 90), .completed)
        XCTAssertEqual(blocks.count, 1)
        XCTAssertEqual(block.buttons.matching(NSPredicate(format: "label == %@", buttonLabel)).count, 1)
        XCTAssertTrue(followUp.isEnabled)

        let originalRecord = try savedConversation(prompt: submittedPrompt)
        let conversationID = try XCTUnwrap(originalRecord.value["conversationID"] as? String)
        XCTAssertNotNil(UUID(uuidString: conversationID))
        let firstHistory = try XCTUnwrap(originalRecord.value["history"] as? [String: Any])
        let firstMessages = try XCTUnwrap(firstHistory["messages"] as? [[String: Any]])
        XCTAssertEqual(firstMessages.count, 2)
        let firstAnswer = try XCTUnwrap(firstMessages.first { ($0["role"] as? String) == "assistant" })
        let firstAnswerID = try XCTUnwrap(firstAnswer["id"] as? String)
        XCTAssertEqual((firstAnswer["content"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), expectedOpenUI)
        XCTAssertNil(firstHistory["messageCapabilities"])

        // Read the ORIGINAL SDK metadata alongside the ORIGINAL app transcript.
        // Each real catalog receipt supplies its actual session/context/run; no
        // expected session ID or successful run is manufactured by this test.
        func runEvidence(_ record: [String: Any], assistantIDs: [String]) throws
            -> (session: [String: Any], runs: [String], entries: [[String: Any]], model: Any) {
            XCTAssertEqual(record["conversationID"] as? String, conversationID)
            let metadata = try XCTUnwrap(record["metadata"] as? [String: Any])
            XCTAssertEqual(metadata["conversationID"] as? String, conversationID)
            let entries = try XCTUnwrap(metadata["entries"] as? [[String: Any]])
            let history = try XCTUnwrap(record["history"] as? [String: Any])
            let activities = try XCTUnwrap(history["activities"] as? [[String: Any]])
            let sources = try XCTUnwrap(history["sources"] as? [[String: Any]])
            XCTAssertEqual(activities.count, assistantIDs.count)
            XCTAssertEqual(sources.count, assistantIDs.count)
            let identities = entries.filter {
                (($0["payload"] as? [String: Any])?["hostResultIdentity"] as? [String: Any]) != nil
            }
            XCTAssertEqual(identities.count, assistantIDs.count)
            var retainedSession: [String: Any]?
            var runs: [String] = []
            for (index, entry) in identities.enumerated() {
                let assistantID = try XCTUnwrap(assistantIDs.indices.contains(index) ? assistantIDs[index] : nil)
                let run = try XCTUnwrap(entry["runID"] as? String)
                XCTAssertNotNil(UUID(uuidString: run)); runs.append(run)
                let payload = try XCTUnwrap(entry["payload"] as? [String: Any])
                let identity = try XCTUnwrap(payload["hostResultIdentity"] as? [String: Any])
                let call = try XCTUnwrap(identity["call"] as? [String: Any])
                let session = try XCTUnwrap(call["session"] as? [String: Any])
                XCTAssertNotNil(UUID(uuidString: try XCTUnwrap(session["id"] as? String)))
                XCTAssertEqual(session["conversationID"] as? String, conversationID)
                XCTAssertEqual(call["runID"] as? String, run)
                if let retainedSession { XCTAssertEqual(try json(session), try json(retainedSession)) }
                else { retainedSession = session }
                let providerID = try XCTUnwrap(call["providerCallID"] as? String)
                let resultID = try XCTUnwrap(identity["resultID"] as? String)
                XCTAssertNotNil(UUID(uuidString: resultID))
                let rows = activities.filter {
                    ($0["messageID"] as? String) == assistantID && ($0["id"] as? String) == providerID
                }
                XCTAssertEqual(rows.count, 1)
                let activity = try XCTUnwrap(rows.first)
                XCTAssertEqual(activity["name"] as? String, "otzaria_catalog_resolve_reference")
                XCTAssertEqual(activity["status"] as? String, "Completed")
                XCTAssertEqual(activity["isActive"] as? Bool, false)
                let arguments = try XCTUnwrap(activity["arguments"] as? String)
                XCTAssertEqual(try json(JSONSerialization.jsonObject(with: Data(arguments.utf8))), argumentsJSON)
                let resultText = try XCTUnwrap(activity["result"] as? String)
                let result = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(resultText.utf8)) as? [String: Any])
                XCTAssertEqual(result["requestId"] as? String, resultID)
                XCTAssertEqual(result["action"] as? String, "catalog.resolveReference")
                XCTAssertEqual(result["status"] as? String, "completed")
                XCTAssertEqual(result["backend"] as? String, "otzaria")
                let sourceRows = sources.filter {
                    ($0["id"] as? String) == resultID && ($0["messageID"] as? String) == assistantID
                }
                XCTAssertEqual(sourceRows.count, 1)
                let sameRun = entries.filter { ($0["runID"] as? String) == run }
                let payloads = try sameRun.map { try XCTUnwrap($0["payload"] as? [String: Any]) }
                XCTAssertFalse(payloads.contains { $0["failed"] != nil || $0["cancelled"] != nil })
                let finished = payloads.compactMap { $0["finished"] as? [String: Any] }
                XCTAssertEqual(finished.count, 1)
                XCTAssertEqual(try XCTUnwrap(finished.first)["reason"] as? String, "stop")
                let calls = payloads.compactMap { $0["toolCall"] as? [String: Any] }
                XCTAssertEqual(calls.count, 1)
                XCTAssertEqual(try XCTUnwrap(calls.first)["alias"] as? String, "otzaria_catalog_resolve_reference")
                XCTAssertEqual(try XCTUnwrap(calls.first)["providerCallID"] as? String, providerID)
                XCTAssertEqual(payloads.filter { $0["toolResult"] != nil }.count, 1)
            }
            XCTAssertEqual(Set(runs).count, assistantIDs.count)
            XCTAssertEqual(Set(entries.compactMap { $0["runID"] as? String }), Set(runs))
            return (try XCTUnwrap(retainedSession), runs, entries, try XCTUnwrap(metadata["model"]))
        }
        let firstRun = try runEvidence(originalRecord.value, assistantIDs: [firstAnswerID])
        snapshot("hanlin-live-continuation-original-completed-openui")

        let unsentDraft = "UNSENT_CONTINUATION_DRAFT_" + nonce
        press(editor); editor.typeText(unsentDraft)
        XCTAssertEqual(editor.value as? String, unsentDraft)
        press(app.buttons["otzaria-hanlin-capabilities-menu"])
        press(app.buttons["otzaria-hanlin-choose-capabilities"])
        let picker = app.descendants(matching: .any)["otzaria-hanlin-capability-selection"].firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout: 30))
        let skillButtons = picker.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND identifier CONTAINS %@",
            "hanlin-capability-attach-", "hanlin.skills"))
        XCTAssertTrue(skillButtons.firstMatch.waitForExistence(timeout: 15),
            "An actual enabled original Skill must be available; absence is a failed prerequisite, never a fixture fallback")
        let selectedSkill = skillButtons.firstMatch
        for _ in 0..<4 where !selectedSkill.isHittable { picker.swipeUp() }
        let selectedSkillIdentifier = selectedSkill.identifier
        press(selectedSkill)
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"), object: picker
        )], timeout: 15), .completed)
        let pending = try readRecord(originalRecord.url)
        let pendingHistory = try XCTUnwrap(pending["history"] as? [String: Any])
        XCTAssertEqual(pendingHistory["draft"] as? String, unsentDraft)
        XCTAssertEqual(try json(try XCTUnwrap(pendingHistory["messages"])), try json(firstMessages))
        XCTAssertNil(pendingHistory["messageCapabilities"])
        let pendingCapabilities = try XCTUnwrap(pendingHistory["draftCapabilities"] as? [[String: Any]])
        XCTAssertEqual(pendingCapabilities.count, 1)
        let capability = try XCTUnwrap(pendingCapabilities.first)
        let attachmentID = try XCTUnwrap(capability["id"] as? String)
        XCTAssertNotNil(UUID(uuidString: attachmentID))
        let reference = try XCTUnwrap(capability["reference"] as? [String: Any])
        XCTAssertEqual(reference["kind"] as? String, "skill")
        XCTAssertEqual(reference["sourceID"] as? String, "hanlin.skills")
        let capabilityID = try XCTUnwrap(reference["capabilityID"] as? String)
        XCTAssertFalse(capabilityID.isEmpty)
        let referenceID = ["skill", "hanlin.skills", capabilityID].map { "\($0.utf8.count):\($0)" }.joined()
        XCTAssertEqual(selectedSkillIdentifier, "hanlin-capability-attach-" + referenceID)
        let revision = try XCTUnwrap(reference["revision"] as? String)
        XCTAssertNotNil(revision.range(of: #"\A[a-f0-9]{64}\z"#, options: .regularExpression))
        let removeChip = app.buttons["hanlin-capability-remove-" + attachmentID]
        XCTAssertTrue(removeChip.waitForExistence(timeout: 15))
        let editChipIdentifier = "hanlin-capability-edit-" + attachmentID + "-" + referenceID
        XCTAssertTrue(app.buttons[editChipIdentifier].exists)

        let transcript = app.scrollViews["otzaria-hanlin-transcript"]
        XCTAssertTrue(transcript.waitForExistence(timeout: 15))
        for _ in 0..<4 where !followUp.isHittable { transcript.swipeUp() }
        XCTAssertEqual(editor.value as? String, unsentDraft)
        snapshot("hanlin-live-continuation-unsent-draft-and-original-skill")
        // Exactly one click, after the first producer and consumer completed.
        // Do not press Send, retry the model, replace the response or re-open chat.
        press(followUp)
        let answer = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", completedMarker)).firstMatch
        XCTAssertTrue(answer.waitForExistence(timeout: 180),
            "The original OpenUI action must produce one real second provider turn")
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"), object: app.buttons["otzaria-hanlin-stop"]
        )], timeout: 90), .completed)
        XCTAssertEqual(editor.value as? String, unsentDraft)
        XCTAssertTrue(removeChip.exists)
        XCTAssertEqual(app.buttons.matching(identifier: editChipIdentifier).count, 1)
        XCTAssertFalse(app.buttons["otzaria-hanlin-reconnect"].exists)
        XCTAssertEqual(app.otherElements.matching(identifier: "hanlin-native-sheet").count, 1)

        let finalRecord = try savedConversation(prompt: submittedPrompt)
        XCTAssertEqual(finalRecord.url, originalRecord.url)
        let finalHistory = try XCTUnwrap(finalRecord.value["history"] as? [String: Any])
        let finalMessages = try XCTUnwrap(finalHistory["messages"] as? [[String: Any]])
        XCTAssertEqual(finalMessages.count, 4)
        XCTAssertEqual(try json(Array(finalMessages.prefix(2))), try json(firstMessages))
        let users = finalMessages.filter { ($0["role"] as? String) == "user" }
        XCTAssertEqual(users.count, 2)
        XCTAssertEqual(users.filter { ($0["content"] as? String) == submittedPrompt }.count, 1)
        XCTAssertEqual(users.filter { ($0["content"] as? String) == question }.count, 1,
            "The exact original action question/nonce must be appended once")
        XCTAssertFalse(finalMessages.contains { ($0["content"] as? String)?.contains(unsentDraft) == true })
        XCTAssertEqual(finalHistory["draft"] as? String, unsentDraft)
        XCTAssertEqual(try json(try XCTUnwrap(finalHistory["draftCapabilities"])), try json(pendingCapabilities))
        XCTAssertNil(finalHistory["messageCapabilities"],
            "The original store must not attach the user's pending capability to either sent message")
        let secondAnswer = try XCTUnwrap(finalMessages.last)
        XCTAssertEqual(secondAnswer["role"] as? String, "assistant")
        XCTAssertEqual((secondAnswer["content"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), completedMarker)
        let secondAnswerID = try XCTUnwrap(secondAnswer["id"] as? String)
        let finalRuns = try runEvidence(finalRecord.value, assistantIDs: [firstAnswerID, secondAnswerID])
        XCTAssertEqual(try json(finalRuns.session), try json(firstRun.session),
            "Both actual original host calls must retain the exact same SDK session and context")
        XCTAssertEqual(finalRuns.runs.first, firstRun.runs.first)
        XCTAssertEqual(try json(Array(finalRuns.entries.prefix(firstRun.entries.count))), try json(firstRun.entries))
        XCTAssertEqual(try json(finalRuns.model), try json(firstRun.model))
        XCTAssertFalse(try json(finalRuns.entries).contains(unsentDraft))
        XCTAssertFalse(try json(finalRuns.entries).contains(attachmentID))
        XCTAssertEqual(try Self.readerReceiptLines(readerLog), originalReaderReceipts,
            "A conversational follow-up must not perform a hidden native source navigation")
        XCTAssertEqual(try JSONDecoder().decode(Workspace.self,
            from: Data(contentsOf: workspaceSidecarURL())).owner(), originalOwner)

        let diagnosticURL = container.appendingPathComponent("Documents/otzaria-hanlin-connection-stages-" + nonce + ".json")
        let diagnostic = try readRecord(diagnosticURL)
        XCTAssertEqual(diagnostic["schemaVersion"] as? Int, 1)
        XCTAssertEqual(diagnostic["overflow"] as? Bool, false)
        let events = try XCTUnwrap(diagnostic["events"] as? [[String: Any]])
        func stages(_ name: String) -> [[String: Any]] { events.filter { ($0["stage"] as? String) == name } }
        XCTAssertEqual(stages("inputConsumed").count, 1)
        XCTAssertEqual(stages("configurationCompleted").count, 1)
        XCTAssertEqual(stages("openIssued").count, 1)
        XCTAssertEqual(stages("streamOpening").count, 2)
        XCTAssertEqual(stages("streamFinished").count, 2)
        XCTAssertEqual(stages("sendSettled").count, 2)
        XCTAssertTrue(stages("streamFailed").isEmpty)
        XCTAssertTrue(stages("sessionInvalidated").isEmpty)
        let completions = stages("runCompletionObserved")
        XCTAssertEqual(completions.count, 2)
        for completion in completions {
            let flags = try XCTUnwrap(completion["flags"] as? [String: Bool])
            XCTAssertEqual(flags["matchingSession"], true)
            XCTAssertEqual(flags["completionSucceeded"], true)
            XCTAssertEqual(flags["completionCancelled"], false)
            XCTAssertEqual(flags["completionFailed"], false)
        }
        snapshot("hanlin-live-continuation-second-turn-completed-draft-preserved")
        let proof: [String: Any] = [
            "status": "NATIVE_ASSERTIONS_COMPLETED", "selector": "HanlinLiveProviderAcceptanceTests/testOriginalLiveProviderContinuesOpenUIAndPreservesUnsentDraftCapabilities",
            "nonce": nonce, "model": model, "conversationID": conversationID,
            "sessionID": try XCTUnwrap(finalRuns.session["id"]), "runIDs": finalRuns.runs,
            "renderTarget": "swiftui", "openUIContainer": "hanlin-openui-swiftui-0",
            "followUpButtonLabel": buttonLabel, "followUpQuestion": question,
            "capabilityPickerIdentifier": selectedSkillIdentifier, "capabilityID": capabilityID,
            "attachmentID": attachmentID, "capabilityRevision": revision,
            "nativeFollowUpActivations": 1, "completedOriginalRuns": 2,
            "unsentDraftPreserved": true, "unsentCapabilityPreserved": true,
            "savedMessageCapabilityAttachmentsAbsent": true, "providerWireBodyInspected": false,
            "credentialTypedOrExported": false, "workspacePreserved": true
        ]
        let proofURL = container.appendingPathComponent("Documents/otzaria-hanlin-live-continuation-" + nonce + ".json")
        XCTAssertFalse(FileManager.default.fileExists(atPath: proofURL.path), "Never replace a previous live witness")
        try JSONSerialization.data(withJSONObject: proof, options: [.sortedKeys]).write(to: proofURL, options: .withoutOverwriting)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: proofURL.path)
        print("OTZARIA_HANLIN_LIVE_CONTINUATION_COMPLETED=" + nonce)
    }
}
