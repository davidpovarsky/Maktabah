//
//  MaktabahUITestBase.swift
//  Maktabah-iOSUITests
//
//  Shared test base for iPad / iOS acceptance tests.
//

import XCTest

public enum TestTier: String, Sendable {
    case smoke = "smoke"         // Tier S: fast smoke fixture
    case realUI = "realUI"       // Tier R: normal app bootstrap, no smoke bypass
    case production = "production" // Tier P: full production Otzaria data profile
}

public struct TestRenderedHighlightSnapshot: Codable, Sendable {
    public let searchHighlightCount: Int
    public let annotationHighlightCount: Int
    public let segmentSelectionCount: Int
    public let totalHighlights: Int
    public let locator: String?
    public let renderGeneration: Int

    public static func fromJSON(_ jsonString: String) -> TestRenderedHighlightSnapshot? {
        guard let data = jsonString.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(TestRenderedHighlightSnapshot.self, from: data)
    }
}

class MaktabahUITestBase: XCTestCase {
    var app: XCUIApplication!
    private let workspaceTestNamespace = UUID().uuidString
    var isolatesStudyWorkspace: Bool { true }

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication(bundleIdentifier: "com.davidpovarsky.chavrusatext")

        addUIInterruptionMonitor(withDescription: "Dismiss Alerts") { alert in
            let button = alert.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'אישור' OR label CONTAINS[c] 'OK' OR label CONTAINS[c] 'Allow'")).firstMatch
            if button.exists {
                button.tap()
                return true
            }
            return false
        }
    }

    override func tearDownWithError() throws {
        recordRuntime27Configuration(stage: "tearDown")
        app = nil
    }

    /// Evidence only: does not alter launch arguments, UI assertions or timeouts.
    /// Locale is explicitly the launched app's argument, not an inferred rendering
    /// result. Localization/RTL correctness remains a separate native assertion.
    private func recordRuntime27Configuration(stage: String) {
        guard ProcessInfo.processInfo.environment["RUNTIME27_RECORD_CONFIGURATION"] == "1",
              let app else { return }
        let arguments = app.launchArguments
        guard let position = arguments.lastIndex(of: "-AppleLocale"),
              arguments.indices.contains(position + 1) else { return }
        let observation: [String: Any] = [
            "test": name,
            "stage": stage,
            "bundle_id": "com.davidpovarsky.chavrusatext",
            "locale": arguments[position + 1],
            "locale_source": "XCUIApplication.launchArguments/-AppleLocale",
            "orientation": XCUIDevice.shared.orientation.rawValue,
            "orientation_source": "XCUIDevice.shared.orientation",
            "foreground": app.state == .runningForeground
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: observation, options: [.sortedKeys]),
              let json = String(data: data, encoding: .utf8) else { return }
        print("R27_RUNTIME_CONFIGURATION " + json)
    }

    @discardableResult
    func launchWithTier(
        _ tier: TestTier,
        scenario: String? = nil,
        backend: String = "sefaria",
        extraArgs: [String] = [],
        language: String = "he",
        locale: String = "he_IL",
        extraEnvironment: [String: String] = [:]
    ) -> XCUIApplication {
        let app = XCUIApplication(bundleIdentifier: "com.davidpovarsky.chavrusatext")
        var args: [String] = []
        var env: [String: String] = [:]

        switch tier {
        case .smoke:
            args += [
                "-OtzariaDataProfile", "miniTest10",
                "-smokeBypassBootstrap"
            ]
            if let scenario {
                args += ["-smokeScenario", scenario]
            }
            args += ["-smokeBackend", backend]
            env["OTZARIA_DATA_PROFILE"] = "miniTest10"
            env["SIMCTL_CHILD_OTZARIA_DATA_PROFILE"] = "miniTest10"

        case .realUI:
            if let scenario {
                args += ["-smokeScenario", scenario]
            }
            args += [
                "-OtzariaDataProfile", "miniTest10"
            ]
            env["OTZARIA_DATA_PROFILE"] = "miniTest10"
            env["SIMCTL_CHILD_OTZARIA_DATA_PROFILE"] = "miniTest10"

        case .production:
            args += [
                "-OtzariaDataProfile", "production",
                "-preferredBackend", backend,
                "-smokeBackend", backend
            ]
            if let scenario {
                args += ["-smokeScenario", scenario]
            }
            env["OTZARIA_DATA_PROFILE"] = "production"
            env["SIMCTL_CHILD_OTZARIA_DATA_PROFILE"] = "production"
            if let sharedRoot = ProcessInfo.processInfo.environment["OTZARIA_SHARED_ROOT_OVERRIDE"] {
                env["OTZARIA_SHARED_ROOT_OVERRIDE"] = sharedRoot
                env["SIMCTL_CHILD_OTZARIA_SHARED_ROOT_OVERRIDE"] = sharedRoot
            }
            if let dbPath = ProcessInfo.processInfo.environment["OTZARIA_PRODUCTION_DB_PATH"] {
                env["OTZARIA_PRODUCTION_DB_PATH"] = dbPath
                env["SIMCTL_CHILD_OTZARIA_PRODUCTION_DB_PATH"] = dbPath
            }
        }

        args += [
            "-AppleLanguages", "(\(language))",
            "-AppleLocale", locale
        ] + extraArgs
        if isolatesStudyWorkspace && tier != .production && !args.contains("-studyWorkspaceTestingNamespace") {
            // Isolate sidecars across independent tests while preserving state
            // across relaunches within a test. All reader features stay enabled.
            args += ["-studyWorkspaceTestingNamespace", workspaceTestNamespace]
        }

        app.launchArguments = args
        env.merge(extraEnvironment) { _, extra in extra }
        for (k, v) in env {
            app.launchEnvironment[k] = v
        }
        app.launch()
        self.app = app
        recordRuntime27Configuration(stage: "launch")
        return app
    }

    @discardableResult
    func launchWithScenario(
        _ scenario: String,
        backend: String = "sefaria",
        extraArgs: [String] = [],
        language: String = "he",
        locale: String = "he_IL"
    ) -> XCUIApplication {
        launchWithTier(
            .smoke,
            scenario: scenario,
            backend: backend,
            extraArgs: extraArgs,
            language: language,
            locale: locale
        )
    }

    func getRenderedHighlightSnapshot() -> TestRenderedHighlightSnapshot? {
        let diagnostics = app.otherElements["reader-rendered-highlight-diagnostics"]
        if diagnostics.waitForExistence(timeout: 6.0), let val = diagnostics.value as? String {
            return TestRenderedHighlightSnapshot.fromJSON(val)
        }
        let textView = app.textViews["reader-text"]
        if textView.waitForExistence(timeout: 6.0), let val = textView.value as? String {
            return TestRenderedHighlightSnapshot.fromJSON(val)
        }
        return nil
    }

    /// Follow the actual two-page sidebar when present; original 9401 already
    /// presents its TOC in the middle column and needs no extra interaction.
    func revealTableOfContentsPageIfPresent() {
        let page = app.buttons["reader-sidebar-page-1"]
        if page.exists {
            if page.frame.isEmpty || !page.frame.intersects(app.frame) {
                let toggle = app.buttons["reader-host-sidebar-toggle"]
                XCTAssertTrue(toggle.waitForExistence(timeout: 10))
                toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            }
            XCTAssertTrue(page.waitForExistence(timeout: 10))
            page.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
    }

    func dismissAlertsIfNeeded() {
        if app.alerts.count > 0 {
            let alert = app.alerts.firstMatch
            let okButton = alert.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'אישור' OR label CONTAINS[c] 'OK' OR label CONTAINS[c] 'Allow'")).firstMatch
            if okButton.exists {
                okButton.tap()
            }
        }
    }

    func findTabButton(hebrew: String, english: String) -> XCUIElement {
        let predicate = NSPredicate(format: "label CONTAINS[c] %@ OR label CONTAINS[c] %@", hebrew, english)
        let candidates = app.buttons.matching(predicate)
        let count = candidates.count
        if count > 1 {
            for i in 0..<count {
                let candidate = candidates.element(boundBy: i)
                if candidate.exists && candidate.isHittable {
                    return candidate
                }
            }
        }
        return candidates.firstMatch
    }

    func waitForElement(
        _ element: XCUIElement,
        timeout: TimeInterval = 12.0,
        file: StaticString = #file,
        line: UInt = #line
    ) -> Bool {
        let exists = element.waitForExistence(timeout: timeout)
        XCTAssertTrue(exists, "Expected element to exist: \(element.description)", file: file, line: line)
        return exists
    }

    var isPad: Bool {
        UIDevice.current.userInterfaceIdiom == .pad
    }
}

/// The iPhone keeps "Clear Search Highlights" in the reader's "…" menu, where it exists only while the menu is open.
@MainActor
enum PhoneReaderMenu {
    static func open(in app: XCUIApplication) {
        guard UIDevice.current.userInterfaceIdiom == .phone else { return }
        let more = app.descendants(matching: .any).matching(identifier: "reader-more-menu").firstMatch
        if more.waitForExistence(timeout: 15) { more.tap() }
    }

    static func close(in app: XCUIApplication) {
        guard UIDevice.current.userInterfaceIdiom == .phone else { return }
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8)).tap()
    }
}
