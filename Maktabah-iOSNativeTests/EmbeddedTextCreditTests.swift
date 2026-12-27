import Foundation
import XCTest
@testable import Maayanot

final class EmbeddedTextCreditTests: XCTestCase {
    private typealias Adapter = SefariaEmbeddedTextAdapter
    private let work = "Mishnah Berakhot"
    private var locator: TextLocator {
        TextLocator(backend: .sefariaEmbedded, workKey: work, position: .canonicalRef("\(work) 1"))
    }

    @MainActor
    func testFirstChapterNeedsNoEngineOrDownloadedIndex() async throws {
        let root = TextLocator(backend: .sefariaEmbedded, workKey: work, position: .canonicalRef(work))
        let book = LibraryWork(locator: root, title: work, heTitle: nil, categories: [], description: nil)
        let first = try await SefariaEmbeddedNavigationAdapter.shared.firstReadingUnit(for: book)
        XCTAssertEqual(first, locator)
    }

    @MainActor
    func testUntitledSearchAndTypedReferenceKeepTheCanonicalTractate() async throws {
        let ref = "\(work) 1:3"
        let target = try await SefariaEmbeddedNavigationAdapter.shared.normalizedLocator(for: ref)
        XCTAssertEqual(target.workKey, work)
        XCTAssertEqual(target.position, .canonicalRef(ref))
        XCTAssertEqual(SefariaEmbeddedSearchAdapter.workKey(ref: ref, title: ref), work)
        XCTAssertEqual(SefariaEmbeddedSearchAdapter.workKey(ref: ref, title: nil), work)
        let commentary = "Commentary on \(work)"
        XCTAssertEqual(SefariaEmbeddedSearchAdapter.workKey(ref: "\(commentary) 1:3", title: commentary), commentary)
    }

    func testExplicitRequestCannotFallBackToADifferentEdition() throws {
        let choice = LibraryTextVersionSelection(title: "A", language: "he")
        let json = try Adapter.textParameters(ref: "Test 1", version: choice)
        let params = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        XCTAssertEqual(params["versions"] as? [String: String], ["he": "A"])
        XCTAssertEqual(params["fallbackOnDefaultVersions"] as? Bool, false)
        XCTAssertEqual(params["failSilently"] as? Bool, true)
        let section = try Adapter.decodeSection([
            "heVersionTitle": "B", "he": ["מקור"]
        ], at: locator, version: choice)
        XCTAssertThrowsError(try Adapter.displayedSection(section, version: choice))
    }

    func testOnlyTheSourceChangesAndAnExplicitChoiceSurvives() throws {
        let section = try Adapter.decodeSection(["origin": "remote", "textContent": [
            "sectionRef": "\(work) 1", "heVersionTitle": "A", "heLicense": "Copyright",
            "heVersionSource": "https://example.org/book", "heVersionNotes": "Note",
            "versionTitle": "B", "license": "CC-BY", "content": [
                ["segmentNumber": "1", "he": "מקור", "text": "Example"]
            ]
        ]], at: locator, version: nil)
        XCTAssertEqual(section.versions.map(\.title), ["A", "B"])
        XCTAssertEqual(section.versions.map(\.isSource), [true, false])
        XCTAssertEqual(section.versions.map(\.license), ["Copyright", "CC-BY"])
        XCTAssertEqual(section.versions.first?.sourceURL?.host, "example.org")
        XCTAssertEqual(section.versions.first?.notes, "Note")
        XCTAssertEqual(try Adapter.displayedSection(section, version: .init(title: "A", language: "he")), section)
        for choice: LibraryTextVersionSelection? in [nil, .init(title: "B", language: "en")] {
            let page = try Adapter.displayedSection(section, version: choice)
            XCTAssertEqual(page.versions.first?.title, MishnahEditionPolicy.preferred(for: work)?.title)
            XCTAssertEqual(page.versions.first?.license, "Public Domain")
            XCTAssertEqual(page.versions.last, section.versions.last)
            XCTAssertEqual(page.segments.first?.locator, section.segments.first?.locator)
            XCTAssertEqual(page.segments.first?.translation, "Example")
            XCTAssertNotEqual(page.segments.first?.primaryText, "מקור")
        }
    }

    func testOfflinePointersIdentifyJustTheSelectedVersions() throws {
        let json: [String: Any] = ["origin": "offline", "textContent": [
            "he": ["מקור"], "text": ["Example"], "versions": [
                ["language": "he", "versionTitle": "A"], ["language": "en", "versionTitle": "B"],
                ["language": "he", "versionTitle": "C"]
            ]
        ]]
        let index = [TextVersionMetadata(title: "C", language: "he", actualLanguage: "he",
            sourceURL: nil, license: "CC0", notes: nil, isPrimary: false, heTitle: "דוגמה")]
        let section = try Adapter.decodeSection(json, at: locator, version: nil, index: index)
        XCTAssertEqual(section.origin, .offline)
        XCTAssertEqual(section.versions.map(\.title), ["A", "B"])
        XCTAssertNil(section.versions.first?.license)
        let choice = LibraryTextVersionSelection(title: "C", language: "he")
        let chosen = try Adapter.decodeSection(json, at: locator, version: choice, index: index)
        XCTAssertEqual(chosen.versions.map(\.title), ["C", "B"])
        XCTAssertEqual(chosen.versions.first?.license, "CC0")
        XCTAssertEqual(chosen.versions.first?.heTitle, "דוגמה")
        XCTAssertEqual(chosen.versions.first?.isSource, true)
    }

    func testChapterOutsideTheEditionKeepsItsDownloadedCredit() throws {
        let key = "Mishnah Bikkurim"
        let chapter = TextLocator(backend: .sefariaEmbedded, workKey: key, position: .canonicalRef("\(key) 4"))
        let index = [TextVersionMetadata(title: "Other", language: "he", actualLanguage: "he",
            sourceURL: nil, license: "CC-BY", notes: nil, isPrimary: true)]
        let section = try Adapter.decodeSection(["origin": "offline", "textContent": [
            "he": ["מקור"], "versions": [["language": "he", "versionTitle": "Other"]]
        ]], at: chapter, version: nil, index: index)
        let page = try Adapter.displayedSection(section, version: nil)
        XCTAssertEqual(page.segments.first?.primaryText, "מקור")
        XCTAssertEqual(page.versions.first?.title, "Other")
        XCTAssertEqual(page.versions.first?.license, "CC-BY")
        XCTAssertThrowsError(try Adapter.displayedSection(section, version: MishnahEditionPolicy.preferred(for: key)))
    }

    func testMixedAndEmptyLanguagesCannotIdentifyALine() throws {
        let section = try Adapter.decodeSection([
            "heVersionTitle": "Merged from A, C", "he": ["מקור"],
            "versionTitle": "B", "text": [""]
        ], at: locator, version: nil)
        XCTAssertTrue(section.versions.isEmpty)
    }

    func testRelatedSourceReplacesThePreviewAtItsOwnRef() throws {
        let data = Data(#"[{"ref":"Mishnah Berakhot 1:1","indexTitle":"Mishnah Berakhot","he":"מקור","text":"Example","heVersionTitle":"A"}]"#.utf8)
        let body = try JSONDecoder().decode(SefariaEmbeddedRelationshipsAdapter.RelatedBody.self, from: data)
        let links = try SefariaEmbeddedRelationshipsAdapter.decodeLinks(body, reference: "Genesis 1", catalogWorkKeys: [work])
        let link = try XCTUnwrap(links.first)
        XCTAssertEqual(link.locator.position, .canonicalRef("\(work) 1:1"))
        XCTAssertEqual(link.versionTitle, MishnahEditionPolicy.preferred(for: work)?.title)
        XCTAssertEqual(link.heVersionTitle, MishnahEditionPolicy.metadata(for: work)?.heTitle)
        XCTAssertNotEqual(link.primaryText, "מקור")
        XCTAssertEqual(link.translation, "Example")
    }

    func testEmptyOfflineResponseAndSparseTranslationKeepAddresses() throws {
        let empty = try Adapter.decodeSection(["isOffline": true], at: locator, version: nil)
        XCTAssertEqual(empty.versions.first?.title, MishnahEditionPolicy.edition.title)
        let sparse = try Adapter.decodeSection(["textContent": [
            "sectionRef": work + " 1", "text": ["One", NSNull(), "Three"] as [Any]
        ]], at: locator, version: nil)
        let result = try Adapter.displayedSection(sparse, version: nil)
        XCTAssertNil(result.segments[1].translation)
        XCTAssertEqual(result.segments[2].translation, "Three")
        let numbered = try Adapter.decodeSection(["textContent": [
            "sectionRef": work + " 1", "content": [["segmentNumber": 3, "text": "Third"]]
        ]], at: locator, version: nil)
        XCTAssertEqual(try Adapter.displayedSection(numbered, version: nil).segments[2].translation, "Third")
    }
}
