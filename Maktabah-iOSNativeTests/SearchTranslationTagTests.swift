import XCTest
@testable import Maktabah

/// The "Translation" tag follows what Sefaria says about the edition (`isPrimary`), not the hit's `lang`,
/// which is "he" for Yiddish and "en" also for books written in English (rows as the service sent them,
/// 2026-12-24).
@MainActor
final class SearchTranslationTagTests: XCTestCase {
    private func item(version: String, lang: String, isPrimary: String?) async throws -> SearchResultItem {
        let primary = isPrimary.map { ", \"isPrimary\": \($0)" } ?? ""
        let json = """
        {"hits": {"total": 1, "hits": [{"_score": 1, "_source": {"ref": "Pirkei Avot 1:1", "heRef": "משנה אבות א׳:א׳",
        "path": "Mishnah/Seder Nezikin/Pirkei Avot", "version": "\(version)", "lang": "\(lang)"\(primary)},
        "highlight": {"naive_lemmatizer": ["די <b>תורה</b>"]}}]}}
        """
        let response = try JSONDecoder().decode(SefariaSearchResponseDTO.self, from: Data(json.utf8))
        let page = try await SefariaBackend.shared.remote.projectSearchResponse(
            response, request: LibrarySearchRequest(query: "תורה", offset: 0, limit: 10))
        return try MaayanotBackendAdapter.searchItem(from: try XCTUnwrap(page.hits.first))
    }

    func testTheSourceSaysWhatIsATranslation() async throws {
        let yiddish = try await item(version: "Yehoash (1921) [yi]", lang: "he", isPrimary: "false")
        XCTAssertEqual(yiddish.isTranslation, true)
        let hebrew = try await item(version: "Torat Emet 357", lang: "he", isPrimary: "true")
        XCTAssertEqual(hebrew.isTranslation, false)
        let writtenInEnglish = try await item(version: "Daf Shevui", lang: "en", isPrimary: "true")
        XCTAssertEqual(writtenInEnglish.isTranslation, false)
        let unknown = try await item(version: "Open Mishnah", lang: "en", isPrimary: nil)
        XCTAssertNil(unknown.isTranslation, "not said, so not guessed")
    }

    func testASavedResultKeepsIt() async throws {
        let hit = try await item(version: "Yehoash (1921) [yi]", lang: "he", isPrimary: "false")
        let decoded = try JSONDecoder().decode(SearchResultItem.self, from: JSONEncoder().encode(hit))
        XCTAssertEqual(decoded.isTranslation, true)
        let token = try XCTUnwrap(SavedSearchPassage(hit, order: 0)?.token)
        XCTAssertEqual(SavedSearchPassage(token: token)?.isTranslation, true)
    }

    /// Saved results looked for a text colour while found words are marked with a background.
    func testASavedResultKeepsItsFoundWords() async throws {
        let hit = try await item(version: "Torat Emet 357", lang: "he", isPrimary: "true")
        let token = try XCTUnwrap(SavedSearchPassage(hit, order: 0)?.token)
        let saved = try XCTUnwrap(SavedSearchPassage(token: token))
        let words = saved.marks.map { (saved.snippet as NSString).substring(with: NSRange(location: $0[0], length: $0[1])) }
        XCTAssertEqual(words, ["תורה"])
    }
}
