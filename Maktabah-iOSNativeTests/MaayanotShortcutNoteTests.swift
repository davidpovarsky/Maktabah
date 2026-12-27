import iTorahWindowActions
import OtzariaActionCore
import OtzariaUIRouting
import ChavrusaUIRoutingHost
import XCTest
@testable import Maayanot

/// The note written through the iTorah shortcut: what leaves the app, and whether the link in
/// the note leads back.
@MainActor
final class MaayanotShortcutNoteTests: XCTestCase {
    private func destination(_ link: String) throws -> PublicNavigationSpecV2 {
        #if DEBUG
        let scheme = "maayanot-debug"
        #else
        let scheme = "maayanot"
        #endif
        return try NativePublicNavigationURLV2.decode(XCTUnwrap(URL(string: link)), scheme: scheme,
                                                      registry: MaayanotNativeRoutingComposition.shared.registry)
    }

    /// Longer links are dropped by the shortcut's kit, so a long one must give up its line, not vanish.
    func testLinksLeadToTheirPageInANewTabAndFitTheShortcut() throws {
        for (work, line, page) in [("Genesis", "Genesis 1:3", "Genesis 1"), ("Berakhot", "Berakhot 2a:1", "Berakhot 2a"),
                                   ("Shulchan Arukh, Orach Chayim", "Shulchan Arukh, Orach Chayim 25:3",
                                    "Shulchan Arukh, Orach Chayim 25")] {
            let link = MaayanotShortcutNote.link(to: TextLocator(backend: .sefariaEmbedded, workKey: work,
                                                                 position: .canonicalRef(line)))
            XCTAssertLessThanOrEqual(link.unicodeScalars.count, AppActionRequest.maximumLink, line)
            let route = try destination(link)
            XCTAssertEqual(route.presentation, .newTab)
            let section = try ActionAppIdentityBridge.appLocator(XCTUnwrap(route.content).sectionLocator)
            XCTAssertEqual(section.position, .canonicalRef(page))
            let focus = try XCTUnwrap(route.content?.focusLocator, "the link must keep its line")
            XCTAssertEqual(try ActionAppIdentityBridge.appLocator(focus).position, .canonicalRef(line))
        }
        let long = String(repeating: "Abcdefghij", count: 12)
        let shortened = try destination(MaayanotShortcutNote.link(to: TextLocator(
            backend: .sefariaEmbedded, workKey: long, position: .canonicalRef(long + " 1:3"))))
        XCTAssertNil(shortened.content?.focusLocator)
        XCTAssertNotNil(shortened.content)
        let line = TextLocator(backend: .otzaria, workKey: "1234", position: .legacyLine(1200))
        let content = try XCTUnwrap(destination(MaayanotShortcutNote.link(to: line)).content)
        XCTAssertEqual(try ActionAppIdentityBridge.appLocator(content.sectionLocator), line)
        XCTAssertEqual(MaayanotShortcutNote.link(to: nil), "")
    }

    /// A selection is sent whole or not at all; direction marks the reader adds do not count.
    func testTextThatIsTooLongIsRefusedNotCut() {
        let full = String(repeating: "א", count: AppActionRequest.maximumText)
        XCTAssertTrue(MaayanotShortcutNote.accepts("\u{202B}" + full + "\u{202C}"))
        XCTAssertFalse(MaayanotShortcutNote.accepts(full + "ב"))
    }

    /// iTorah 3.0 answers these actions with an error, so they are absent until 3.1 is released.
    func testTheOtherActionsWaitForTheShortcutThatKnowsThem() throws {
        let words = StudyWorkspaceText(locale: Locale(identifier: "he"))
        XCTAssertEqual(MaayanotShortcutNote.menu(words, text: "א") { _ in } == nil, AppActionRequest.releasedShortcut < 31)
        let menu = try XCTUnwrap(MaayanotShortcutNote.menu(words, text: "א", isAvailable: { _ in true }) { _ in })
        XCTAssertEqual(menu.children.map(\.title), ["שאלה באפליקציית ה-AI", "משימה חדשה", "כל הפעולות של iTorah"])
        let long = String(repeating: "א", count: AppActionRequest.maximumText + 1)
        let refused = try XCTUnwrap(MaayanotShortcutNote.menu(words, text: long, isAvailable: { _ in true }) { _ in })
        XCTAssertTrue(refused.children.allSatisfy { ($0 as? UIAction)?.attributes == .disabled })
    }

    /// Without these entries the two Shortcuts actions show in English on a Hebrew device.
    func testTheWindowActionsHaveHebrewNames() throws {
        let path = try XCTUnwrap(Bundle.main.path(forResource: "he", ofType: "lproj"))
        let hebrew = try XCTUnwrap(Bundle(path: path))
        XCTAssertNotEqual(hebrew.localizedString(forKey: "Get App Window Location", value: nil, table: nil),
                          "Get App Window Location")
    }
}
