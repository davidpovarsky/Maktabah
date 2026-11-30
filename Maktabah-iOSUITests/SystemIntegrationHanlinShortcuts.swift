import AppIntentsTesting
import Foundation
import XCTest

/// Public native UI only. Apple documents shortcuts://create-shortcut as an
/// editor entrypoint. No serialized shortcut, private Workflow API, direct
/// SnippetIntent invocation or synthetic accessibility tree is installed.
extension SystemIntegrationRuntimeBase {
    @MainActor var shortcuts: XCUIApplication { XCUIApplication(bundleIdentifier: "com.apple.shortcuts") }

    @MainActor
    func captureNativeShortcuts(_ name: String) {
        captureSystemState(name)
        let tree = XCTAttachment(string: shortcuts.debugDescription)
        tree.name = name + "-shortcuts-hierarchy"; tree.lifetime = .keepAlways; add(tree)
    }

    @MainActor
    func nativeShortcutButton(_ key: String) throws -> XCUIElement {
        var names = [try label(key, system: true)]
        if key == "shortcutsRun" { names.append(try label("shortcutsRunEditor", system: true)) }
        let query = shortcuts.buttons.matching(NSPredicate(format: "label IN %@", Array(Set(names))))
        try waitUntil("One actual native Shortcuts \(key) control") {
            query.allElementsBoundByIndex.filter { $0.isHittable }.count == 1
        }
        return try XCTUnwrap(query.allElementsBoundByIndex.first(where: { $0.isHittable }))
    }

    @MainActor
    private func nativeSearchField() throws -> XCUIElement {
        try waitUntil("One actual Shortcuts action/entity search field") {
            self.shortcuts.searchFields.allElementsBoundByIndex.filter { $0.isHittable }.count == 1
        }
        return try XCTUnwrap(shortcuts.searchFields.allElementsBoundByIndex.first(where: { $0.isHittable }))
    }

    @MainActor
    private func nativeParameter(_ key: String) throws -> XCUIElement {
        let name = try label(key)
        let query = shortcuts.buttons.matching(NSPredicate(format: "label == %@", name))
        if !query.allElementsBoundByIndex.contains(where: { $0.isHittable }) {
            // Extra parameters use Apple's native disclosure. Its translation
            // is read from the actual SDK-matched runtime, not guessed here.
            try nativeShortcutButton("shortcutsShowMore").tap()
        }
        try waitUntil("Original intent parameter \(name) in native editor") {
            query.allElementsBoundByIndex.filter { $0.isHittable }.count == 1
        }
        return try XCTUnwrap(query.allElementsBoundByIndex.first(where: { $0.isHittable }))
    }

    @MainActor
    private func chooseNativeEntity(_ key: String, query text: String, visibleValue: String) throws {
        try nativeParameter(key).tap()
        let candidates = shortcuts.buttons.matching(NSPredicate(format: "label CONTAINS %@", visibleValue))
        if !candidates.allElementsBoundByIndex.contains(where: { $0.isHittable }) {
            replaceText(try nativeSearchField(), with: text)
        }
        try waitUntil("Exact original entity in the native picker", timeout: 40) {
            candidates.allElementsBoundByIndex.filter { $0.isHittable }.count == 1
        }
        try XCTUnwrap(candidates.allElementsBoundByIndex.first(where: { $0.isHittable })).tap()
    }

    @MainActor
    func createNativeHanlinShortcut(_ input: SystemIntegrationRuntimeInput, fixture: SystemIntegrationHanlinInput,
                                    passage: AnyAppEntity, connection: AnyAppEntity) throws {
        if shortcuts.state != .notRunning { shortcuts.terminate() }
        shortcuts.open(try XCTUnwrap(URL(string: "shortcuts://create-shortcut")))
        XCTAssertTrue(shortcuts.wait(for: .runningForeground, timeout: 20))
        defer { captureNativeShortcuts("actual-shortcuts-editor-inputs") }
        replaceText(try nativeSearchField(), with: try label("hanlinAsk"))
        let actionName = try label("hanlinAsk")
        let actions = shortcuts.buttons.matching(NSPredicate(format: "label == %@", actionName))
        try waitUntil("One discoverable original Ask action") {
            actions.allElementsBoundByIndex.filter { $0.isHittable }.count == 1
        }
        try XCTUnwrap(actions.allElementsBoundByIndex.first(where: { $0.isHittable })).tap()
        let questionLabel = try label("hanlinQuestion")
        var fields = shortcuts.textFields.matching(NSPredicate(format: "label == %@ OR placeholderValue == %@",
                                                               questionLabel, questionLabel))
        if !fields.allElementsBoundByIndex.contains(where: { $0.isHittable }) {
            try nativeParameter("hanlinQuestion").tap()
            fields = shortcuts.textFields
        }
        try waitUntil("One native Question input") {
            fields.allElementsBoundByIndex.filter { $0.isHittable }.count == 1
        }
        let question = try XCTUnwrap(fields.allElementsBoundByIndex.first(where: { $0.isHittable }))
        replaceText(question, with: fixture.question)
        XCTAssertEqual(question.value as? String, fixture.question)
        question.typeText("\n")
        let passageName: String = try passage.name
        let model: String = try connection.model
        XCTAssertEqual(model, fixture.modelID)
        try chooseNativeEntity("hanlinPassage", query: input.source.reference, visibleValue: passageName)
        try chooseNativeEntity("hanlinConnection", query: fixture.modelID, visibleValue: fixture.modelID)
        // The actual peer independently verifies exact original source bytes;
        // a similarly labelled but different entity cannot satisfy this test.
        requireHostTerminated("native Shortcuts creation and parameter selection")
    }

    @MainActor
    func nativeHanlinSnippetText(timeout: TimeInterval) throws -> (XCUIApplication, XCUIElement) {
        let hosts = [shortcuts, springboard]
        try waitUntil("Actual OS presentation of the original interactive snippet", timeout: timeout) {
            hosts.contains { host in
                host.descendants(matching: .any).matching(identifier: "system-hanlin-snippet-text")
                    .allElementsBoundByIndex.filter { $0.isHittable }.count == 1
            }
        }
        for host in hosts {
            let candidates = host.descendants(matching: .any).matching(identifier: "system-hanlin-snippet-text")
                .allElementsBoundByIndex.filter { $0.isHittable }
            if candidates.count == 1 {
                XCTAssertTrue(host.descendants(matching: .any)["system-hanlin-snippet"].exists)
                return (host, candidates[0])
            }
        }
        captureNativeShortcuts("missing-native-snippet")
        throw SystemIntegrationRuntimeFailure.condition("The OS did not present the original snippet")
    }
}
