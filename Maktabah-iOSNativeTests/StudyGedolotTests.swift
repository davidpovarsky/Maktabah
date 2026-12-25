import XCTest
@testable import Maktabah

/// Guards for "Mikraot Gedolot opens complete, and only on books that have it"
/// in docs/FORK_DECISIONS.md.
final class StudyGedolotTests: XCTestCase {
    // MARK: Which books

    func testSefariaBooksAreChosenByTheirExactTitle() {
        for title in ["Genesis", "II Chronicles", "Berakhot", "Mishnah Berakhot", "Pirkei Avot", "Jerusalem Talmud Niddah",
                      "Tosefta Oktsin", "Tosefta Taanit (Lieberman)", "Rif Halakhot Ketanot (Menachot)",
                      "Mishneh Torah, Repentance", "Shulchan Arukh, Yoreh De'ah", "Esther Rabbah", "Pesach Haggadah"] {
            XCTAssertTrue(hasPage(.sefariaEmbedded, title), title)
            XCTAssertTrue(hasPage(.sefaria, title), title)
        }
        for title in ["Rashi on Genesis", "Mishnah Berurah", "Mishneh Torah, Positive Mitzvot", "Sefer HaChinukh",
                      "Jerusalem Talmud Zevachim", "Shekalim", "genesis"] {
            XCTAssertFalse(hasPage(.sefariaEmbedded, title), title)
        }
    }

    func testOtzariaBooksAreChosenByTheirHebrewTitleInAnySpelling() {
        for title in ["בראשית", "תהילים", "תהלים", "קוהלת", "ברכות", "משנה ברכות", "תלמוד ירושלמי בכורים", "רי\"ף ברכות", "רי״ף ברכות",
                      "שולחן ערוך, אורח חיים", "משנה תורה, הלכות תשובה", "רות רבה"] {
            XCTAssertTrue(hasPage(.otzaria, "book:1", title: title), title)
        }
        for title in ["רש״י על בראשית", "משנה ברורה", "משנה תורה, מצוות עשה", "כסף משנה על משנה תורה, הלכות תשובה",
                      "שולחן ערוך הרב", "ערוך השולחן, אורח חיים", ""] {
            XCTAssertFalse(hasPage(.otzaria, "book:1", title: title), title)
        }
        XCTAssertFalse(LibraryStudyGedolotBooks.contains(nil, title: "בראשית"))
    }

    // MARK: Fewer reads

    func testAChapterOfACommentaryIsOneRead() {
        let links = (1...30).map { link(.sefaria, "Rashi on Genesis", "Rashi on Genesis 1:\($0):1") }
            + [link(.sefaria, "Rashi on Genesis", "Rashi on Genesis 2:4:1")]
        let plan = LibraryStudyTextBatches.plan(links, section: place(.sefaria, "Genesis", "Genesis 1"))
        XCTAssertEqual(plan.map(\.links.count), [30, 1])
        XCTAssertEqual(plan[0].scope, place(.sefaria, "Rashi on Genesis", "Rashi on Genesis 1"))
        XCTAssertEqual(plan[1].scope, place(.sefaria, "Rashi on Genesis", "Rashi on Genesis 2:4"))
    }

    func testARangeThatLeavesTheChapterIsReadAlone() {
        let links = [link(.sefaria, "Ramban on Genesis", "Ramban on Genesis 1:31:2-2:1:1"),
                     link(.sefaria, "Ramban on Genesis", "Ramban on Genesis 1:1:1-3")]
        let plan = LibraryStudyTextBatches.plan(links, section: place(.sefaria, "Genesis", "Genesis 1"))
        XCTAssertEqual(plan.map(\.links.count), [1, 1])
        XCTAssertNil(plan[0].scope)
        XCTAssertEqual(plan[1].scope, place(.sefaria, "Ramban on Genesis", "Ramban on Genesis 1"))
    }

    func testTheEmbeddedEngineReadsTheCommentsOfAVerseTogether() {
        let links = ["1:1:1", "1:1:2", "1:2:1"].map { link(.sefariaEmbedded, "Rashi on Genesis", "Rashi on Genesis " + $0) }
        let plan = LibraryStudyTextBatches.plan(links, section: place(.sefariaEmbedded, "Genesis", "Genesis 1"))
        XCTAssertEqual(plan.map(\.links.count), [2, 1])
        XCTAssertTrue(plan.allSatisfy { $0.scope == nil })
    }

    func testEveryLinkGetsItsOwnCommentsFromTheChapter() {
        let work = "Rashi on Genesis"
        let refs = ["1:1:1", "1:1:2", "1:2:1"].map { "\(work) \($0)" }
        let section = LibraryTextSection(locator: place(.sefaria, work, "\(work) 1"), displayRef: "\(work) 1", heRef: nil,
            segments: refs.map { .init(locator: place(.sefaria, work, $0), heRef: nil, primaryText: $0, translation: nil) },
            previous: nil, next: nil, versions: [], links: [], origin: .remote)
        let links = [refs[1], "\(work) 1:1", "\(work) 1:1:2-1:2:1", "\(work) 1:9:1"].map { link(.sefaria, work, $0) }
        let texts = LibraryStudyGraphMapper.texts(in: section, for: links)
        XCTAssertEqual(links.map { texts[$0.id]?.map(\.primaryText) }, [[refs[1]], [refs[0], refs[1]], [refs[1], refs[2]], []])
    }

    // MARK: Fixtures

    private func hasPage(_ backend: BackendID, _ work: String, title: String? = nil) -> Bool {
        LibraryStudyGedolotBooks.contains(place(backend, work, work), title: title)
    }

    private func place(_ backend: BackendID, _ work: String, _ ref: String) -> TextLocator {
        TextLocator(backend: backend, workKey: work, position: .canonicalRef(ref))
    }

    private func link(_ backend: BackendID, _ work: String, _ ref: String) -> LibraryStudyLink {
        let source = LibraryRelatedSource(locator: place(backend, work, ref), displayRef: ref, heRef: nil, category: "Commentary",
            type: "commentary", collectiveTitle: nil, heCollectiveTitle: nil, primaryText: nil, translation: nil,
            versionTitle: nil, heVersionTitle: nil, license: nil)
        return LibraryStudyLink(id: ref, sourceLocators: [place(backend, "Genesis", "Genesis 1:1")],
                                targetLocators: [source.locator], source: source)
    }
}
