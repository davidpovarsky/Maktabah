import SwiftUI
import XCTest
@testable import Maktabah

/// The contents of Peninei Halakhah, Prayer read "פרק ט״ז" beside "6", "7", "12", with a "Topic" tab.
final class ContentsLanguageTests: XCTestCase {
    /// The index as this app gets it for that book: English section names only, and an unnamed main part.
    private let peninei = #"{"nodeType":"SchemaNode","key":"Peninei Halakhah, Prayer","nodes":[{"nodeType":"JaggedArrayNode","depth":1,"addressTypes":["Integer"],"sectionNames":["Paragraph"],"key":"Introduction"},{"nodeType":"JaggedArrayNode","depth":3,"addressTypes":["Integer","Section","Integer"],"sectionNames":["Chapter","Section","Paragraph"],"default":true,"key":"default"}]}"#
    private let topic = #"{"Topic":{"nodes":[{"nodeType":"ArrayMapNode","depth":0,"wholeRef":"Peninei Halakhah, Prayer 1:6","refs":[],"titles":[{"lang":"en","primary":true,"text":"6  The Standardized Wording"},{"lang":"he","primary":true,"text":"ו – הנוסח הקבוע"}]}]}}"#

    private func structures(_ schema: String, title: String, chapters: String, alternates: String? = nil,
                            hebrew: Bool) throws -> [LibraryNavigationStructure] {
        func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
            try JSONDecoder().decode(type, from: Data(json.utf8))
        }
        let shape = SefariaShapeDTO(isComplex: nil, heTitle: nil, title: title, length: nil,
                                    chapters: try decode(SefariaJSONValue.self, chapters))
        return SefariaNavigationParser.structures(
            shapes: [shape], schema: try decode(SefariaJSONValue.self, schema),
            alternateStructures: try alternates.map { try decode([String: SefariaJSONValue].self, $0) },
            indexTitle: title, prefersHebrew: hebrew)
    }

    func testHebrewContentsAreHebrewAtEveryLevel() throws {
        let result = try structures(peninei, title: "Peninei Halakhah, Prayer", chapters: "[[4,4,8,4,6,6],[5]]",
                                    alternates: topic, hebrew: true)
        XCTAssertEqual(result.map(\.title), ["פרקים", "נושאים"])
        XCTAssertEqual(result[0].nodes.map(\.title), ["פרק א׳", "פרק ב׳"])
        XCTAssertEqual(result[0].nodes[0].children.map(\.title),
                       ["סעיף א׳", "סעיף ב׳", "סעיף ג׳", "סעיף ד׳", "סעיף ה׳", "סעיף ו׳"])
        XCTAssertEqual(result[1].nodes.map(\.title), ["ו – הנוסח הקבוע"])
        // Only the words change; the place a row opens does not.
        XCTAssertEqual(result[0].nodes[0].children[5].locator.position, .canonicalRef("Peninei Halakhah, Prayer 1:6"))
    }

    func testEnglishContentsAreEnglish() throws {
        let result = try structures(peninei, title: "Peninei Halakhah, Prayer", chapters: "[[4,4],[5]]",
                                    alternates: topic, hebrew: false)
        XCTAssertEqual(result.map(\.title), ["Chapters", "Topics"])
        XCTAssertEqual(result[0].nodes.map(\.title), ["Chapter 1", "Chapter 2"])
        XCTAssertEqual(result[0].nodes[0].children.map(\.title), ["Section 1", "Section 2"])
    }

    /// The name is the source's own; a level without one has the number alone.
    func testEnglishContentsNameTheirRealDivisions() throws {
        func first(_ names: String, _ types: String = #"["Integer","Integer"]"#) throws -> [String] {
            let result = try structures(#"{"nodeType":"JaggedArrayNode","depth":2,"addressTypes":\#(types)\#(names)}"#,
                                        title: "Work", chapters: "[[1]]", hebrew: false)
            return [result[0].nodes[0].title, result[0].nodes[0].children[0].title]
        }
        XCTAssertEqual(try first(#","sectionNames":["Siman","Seif"]"#), ["Siman 1", "Seif 1"])
        XCTAssertEqual(try first(#","sectionNames":["Chapter","Mishnah"]"#), ["Chapter 1", "Mishnah 1"])
        XCTAssertEqual(try first(""), ["1", "1"])
        XCTAssertEqual(try first(#","sectionNames":["Daf","Line"]"#, #"["Talmud","Integer"]"#), ["2a", "Line 1"])
    }

    @MainActor func testOnlyEnglishRowsOfTheEnglishAppReadFromTheLeft() {
        XCTAssertEqual(iOSTOCView.listDirection(app: .leftToRight, headings: ["Chapter 1", "Chapter 2"]), .leftToRight)
        XCTAssertEqual(iOSTOCView.listDirection(app: .leftToRight, headings: ["1", "2a"]), .leftToRight)
        XCTAssertEqual(iOSTOCView.listDirection(app: .leftToRight, headings: ["פרק א׳"]), .rightToLeft)
        XCTAssertEqual(iOSTOCView.listDirection(app: .rightToLeft, headings: ["פרק א׳"]), .rightToLeft)
        XCTAssertEqual(iOSTOCView.listDirection(app: .rightToLeft, headings: ["1"]), .rightToLeft)
    }

    func testTheSourceNamesItsSections() throws {
        func first(_ names: String, _ types: String = #"["Integer","Integer"]"#) throws -> [String] {
            let result = try structures(#"{"nodeType":"JaggedArrayNode","depth":2,"addressTypes":\#(types),\#(names)}"#,
                                        title: "Work", chapters: "[[1]]", hebrew: true)
            return [result[0].title, result[0].nodes[0].title, result[0].nodes[0].children[0].title]
        }
        XCTAssertEqual(try first(#""sectionNames":["Siman","Seif"]"#), ["סימנים", "סימן א׳", "סעיף א׳"])
        XCTAssertEqual(try first(#""sectionNames":["Chapter","Mishnah"]"#), ["פרקים", "פרק א׳", "משנה א׳"])
        // The Hebrew names of the source come first, and a level nobody named has the letters alone.
        XCTAssertEqual(try first(#""sectionNames":["Chapter","Section"],"heSectionNames":["שער","הלכה"]"#),
                       ["פרקים", "שער א׳", "הלכה א׳"])
        // A Section that holds the chapters is a part of the book, not a passage.
        XCTAssertEqual(Array(try first(#""sectionNames":["Section","Chapter"]"#).dropFirst()), ["חלק א׳", "פרק א׳"])
        XCTAssertEqual(try first(#""sectionNames":["Chapter","Unknown"]"#), ["פרקים", "פרק א׳", "א׳"])
        XCTAssertEqual(try first(#""sectionNames":["Daf","Line"]"#, #"["Talmud","Integer"]"#)[1], "ב׳ ע״א")
    }

    func testTheEmbeddedLibraryReadsTheSame() throws {
        let schema = #"{"nodeType":"JaggedArrayNode","depth":3,"addressTypes":["Integer","Integer","Integer"],"sectionNames":["Chapter","Section","Paragraph"],"content_counts":[[2,1]]}"#
        let result = try SefariaNavigationParser.mobileIndexStructures(
            schema: JSONDecoder().decode(SefariaJSONValue.self, from: Data(schema.utf8)),
            indexTitle: "Work", prefersHebrew: true)
        XCTAssertEqual(result[0].nodes.map(\.title), ["פרק א׳"])
        XCTAssertEqual(result[0].nodes[0].children.map(\.title), ["סעיף א׳", "סעיף ב׳"])
    }

    /// The slider spans the whole book, and its ends read "חלק א׳" and "חלק ג׳" of two different chapters.
    @MainActor func testAPlaceOnTheSliderNamesItsChapter() throws {
        for (hebrew, places) in [(true, ["פרק א׳, סעיף א׳", "פרק ב׳, סעיף ג׳"]), (false, ["Chapter 1, Section 1", "Chapter 2, Section 3"])] {
            let model = BookTOCViewModel(connFactory: { BookConnection() })
            model.navigationStructures = try structures(peninei, title: "Peninei Halakhah, Prayer",
                                                        chapters: "[[4,4],[5,1,2]]", alternates: topic, hebrew: hebrew)
            let items = model.flatNavigationItems(for: try XCTUnwrap(model.navigationStructures.first).id)
            XCTAssertEqual([items.first, items.last].compactMap { $0 }.map(model.placeTitle), places)
        }
    }
}
