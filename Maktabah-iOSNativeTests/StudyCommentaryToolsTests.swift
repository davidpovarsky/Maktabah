import SwiftUI
import XCTest
@testable import Maayanot

/// Guards for "Commentaries below the text" in docs/FORK_DECISIONS.md.
@MainActor
final class StudyCommentaryToolsTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suite: String!

    override func setUp() async throws {
        suite = "study-commentary-tools-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDown() async throws { defaults.removePersistentDomain(forName: suite) }

    // MARK: Name

    func testTheLayoutHasItsDescriptiveNameAndItsOldSavedValue() {
        XCTAssertEqual(LibraryStudyLayoutMode.integrated.title(locale: Locale(identifier: "he")), "מפרשים מתחת לטקסט")
        XCTAssertEqual(LibraryStudyLayoutMode.integrated.title(locale: Locale(identifier: "en")), "Commentaries Below the Text")
        XCTAssertEqual(LibraryStudyLayoutMode(rawValue: "integrated"), .integrated)
    }

    // MARK: Folding

    func testAFoldedCommentaryIsKeptWithTheTab() throws {
        let saved = LibraryStudyLayoutPreferences(mode: .integrated, collapsedSourceIDs: ["comment|a", "verse"])
        let restored = try JSONDecoder().decode(LibraryStudyLayoutPreferences.self, from: JSONEncoder().encode(saved))
        XCTAssertEqual(restored.collapsedSourceIDs, ["comment|a", "verse"])
    }

    // MARK: Box

    func testTheBoxShowsWhatIsHiddenAboveAndBelow() {
        typealias Edges = LibraryStudyCommentBox<EmptyView>.Edges
        XCTAssertEqual(Edges(offset: 0, content: 900, box: 300), Edges(above: false, below: true, fits: false))
        XCTAssertEqual(Edges(offset: 200, content: 900, box: 300), Edges(above: true, below: true, fits: false))
        XCTAssertEqual(Edges(offset: 600, content: 900, box: 300), Edges(above: true, below: false, fits: false))
        XCTAssertEqual(Edges(offset: 0, content: 250, box: 300), Edges(above: false, below: false, fits: true))
        // A part that is still loading may be long.
        XCTAssertFalse(Edges(offset: 0, content: 250, box: 300, isComplete: false).fits)
        // Before the first layout nothing is known, so nothing is said to fit.
        XCTAssertFalse(Edges(offset: 0, content: 0, box: 300).fits)
    }

    // MARK: Bookmarks

    func testTwoCommentsOfOneCommentatorAreTwoBookmarks() {
        let marks = LibraryStudyBookmarks(defaults: defaults)
        marks.toggle(mark("1:1:1")); marks.toggle(mark("1:2:1"))
        XCTAssertEqual(marks.all.map(\.title), ["1:2:1", "1:1:1"])
        XCTAssertEqual(LibraryStudyBookmarks(defaults: defaults).all.map(\.title), ["1:2:1", "1:1:1"])

        marks.toggle(mark("1:1:1"))
        XCTAssertFalse(marks.contains(mark("1:1:1").locator))
        XCTAssertEqual(LibraryStudyBookmarks(defaults: defaults).all.map(\.title), ["1:2:1"])
    }

    func testOnlyTheOpenLibrarysBookmarksAreListed() {
        let marks = LibraryStudyBookmarks(defaults: defaults)
        marks.toggle(mark("1:1:1")); marks.toggle(mark("1:1:1", backend: .sefariaEmbedded))
        XCTAssertEqual(marks.matching("", in: .sefaria).count, 1)
        XCTAssertEqual(marks.matching("1:1", in: .sefariaEmbedded).count, 1)
        XCTAssertTrue(marks.matching("other", in: .sefaria).isEmpty)
    }

    func testAListThatCannotBeReadIsNotWrittenOver() {
        let newer = Data("{\"version\":2}".utf8)
        defaults.set(newer, forKey: "marks")
        let marks = LibraryStudyBookmarks(defaults: defaults, storageKey: "marks")
        marks.toggle(mark("1:1:1"))
        XCTAssertEqual(defaults.data(forKey: "marks"), newer)
        XCTAssertTrue(marks.all.isEmpty)
    }

    private func mark(_ place: String, backend: BackendID = .sefaria) -> LibraryStudyBookmarks.Bookmark {
        .init(locator: TextLocator(backend: backend, workKey: "Rashi on Genesis",
                                   position: .canonicalRef("Rashi on Genesis \(place)")), title: place, excerpt: "")
    }
}
