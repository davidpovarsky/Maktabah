#if os(iOS)
import XCTest
import AppIntents
@testable import Maktabah

@MainActor
final class MaayanotActionsTests: XCTestCase {
    func testExportPreservesLookupSourceAndRTL() throws {
        let file = try MaayanotActions.file(id: "record-9", kind: "location",
            source: "otzaria", title: "פרק", excerpt: "א\r\nב")
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: file.data) as? [String: Any])
        let objects = try XCTUnwrap(body["objects"] as? [[String: Any]])
        XCTAssertEqual(objects.count, 1)
        let object = try XCTUnwrap(objects.first)
        XCTAssertEqual(object["kind"] as? String, "location")
        XCTAssertEqual(object["notes"] as? String, "א\r\nב")
        let json = try XCTUnwrap(object["json"] as? String)
        let reference = try JSONDecoder().decode([String: String].self, from: Data(json.utf8))
        XCTAssertEqual(reference, ["source": "otzaria", "identifier": "record-9"])
    }

    func testNoGrantNeverReadsTheLibrary() async throws {
        try XCTSkipIf(MaayanotActions.enabled, "Requires a fresh host without a grant.")
        let output = try await MaayanotActions.export(id: "record-9", kind: "book", source: "otzaria") {
            XCTFail("Read without permission")
            return ("record-9", "otzaria", "", "")
        }
        XCTAssertNil(output)
    }
}
#endif
