import HanlinChatPresentation
import HanlinLocalization
import XCTest
@testable import Maktabah

/// The assistant's name lives in `Names.xcstrings` alone (see `MaayanotName`).
final class AssistantNameGuardTests: XCTestCase {
    private let hebrew = StudyWorkspaceText(locale: Locale(identifier: "he"))
    private let english = StudyWorkspaceText(locale: Locale(identifier: "en"))

    /// One new value in the table reaches the reader's menu row (`ask`), the
    /// panel's header (`title`) and the names given to the SDK.
    func testANewNameInTheTableReachesTheMenuRowTheHeaderAndTheSDK() throws {
        let given = HanlinHostNames.current
        defer { HanlinHostNames.current = given }
        for (he, en) in [("רב", "Al"), ("העוזר החדש והארוך", "A Considerably Longer Name")] {
            try MaayanotName.$strings.withValue(table(hebrew: he, english: en)) {
                XCTAssertEqual(HanlinLauncherLabels.maayanot(hebrew).title, he)
                XCTAssertEqual(HanlinLauncherLabels.maayanot(hebrew).ask, "שאל את \(he)")
                XCTAssertEqual(HanlinLauncherLabels.maayanot(english).title, en)
                XCTAssertEqual(HanlinLauncherLabels.maayanot(english).ask, "Ask \(en)")
                MaayanotHanlinNames.giveToSDK()
                XCTAssertEqual(HanlinHostNames.current.assistant, MaayanotName.hanlin.text)
            }
        }
    }

    func testTheChatIsToldItsNameFromTheTableAndStaysTruthful() throws {
        try MaayanotName.$strings.withValue(table(hebrew: "רב", english: "Al")) {
            let prompt = MaayanotHanlinNames.chatInstructions(agentPrompt: nil, hostRules: "RULES")
            XCTAssertTrue(prompt.contains("your name is Al (in Hebrew: רב)"))
            XCTAssertTrue(prompt.contains("never deny being an AI"))
            XCTAssertTrue(prompt.contains("which model or provider you run on, answer truthfully"))
            XCTAssertTrue(prompt.hasSuffix("\n\nRULES"))
        }
        // A configured agent keeps its own name.
        XCTAssertEqual(MaayanotHanlinNames.chatInstructions(agentPrompt: "AGENT", hostRules: "RULES"), "AGENT\n\nRULES")
    }

    func testTheAppGivesTheSDKItsNamesAtLaunch() {
        XCTAssertEqual(HanlinHostNames.current.assistant, MaayanotName.hanlin.text)
        XCTAssertNotEqual(HanlinHostNames.current.application, "Hanlin")
    }

    /// Reads the compiled tables of every language, Info.plist texts included.
    /// Only the companion app keeps the old name, because its icon shows it. The
    /// original project's licence is a text file, so it is not in these tables.
    func testNoStringTableRepeatsTheNameOrHoldsTheOldOne() throws {
        let current = [MaayanotName.hanlin.hebrew, MaayanotName.hanlin.english]
        let old = ["hanlin", "האנלין", "הנלין", "翰林"]
        let allowed: Set = ["name.addOnsApp"]
        let files = try XCTUnwrap(FileManager.default.enumerator(at: Bundle.main.bundleURL, includingPropertiesForKeys: nil))
        var tables = 0
        for case let file as URL in files where file.pathExtension == "strings" {
            // Packages bring their own bundles and frameworks; this is the app and its extensions.
            guard !file.pathComponents.contains(where: { $0.hasSuffix(".bundle") || $0.hasSuffix(".framework") }),
                  let table = NSDictionary(contentsOf: file) as? [String: Any] else { continue }
            tables += 1
            for (key, value) in table where !allowed.contains(key) {
                let text = String(describing: value)
                let place = "\(file.lastPathComponent) (\(file.deletingLastPathComponent().lastPathComponent)): \(key)"
                for name in old where text.localizedCaseInsensitiveContains(name) {
                    XCTFail("The old name is in \(place)")
                }
                if key != MaayanotName.hanlin.key, words(text).contains(where: current.contains) {
                    XCTFail("Insert MaayanotName.hanlin instead of the literal name in \(place)")
                }
            }
        }
        XCTAssertGreaterThan(tables, 10)
    }

    private func words(_ text: String) -> [String] {
        text.components(separatedBy: CharacterSet.letters.inverted)
    }

    private func table(hebrew: String, english: String) throws -> Bundle {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".bundle")
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        for (language, name) in [("he", hebrew), ("en", english)] {
            let folder = root.appendingPathComponent(language + ".lproj")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try "\"name.hanlin\" = \"\(name)\";".write(to: folder.appendingPathComponent("Names.strings"),
                                                      atomically: true, encoding: .utf8)
        }
        return try XCTUnwrap(Bundle(url: root))
    }
}
