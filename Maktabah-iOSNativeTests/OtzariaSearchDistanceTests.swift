import Foundation
import Testing
@testable import Maayanot

struct OtzariaSearchDistanceTests {
    @Test func unifiedSearchSeparatesEditDistanceFromWordSpacing() throws {
        for gap in [0, 1, 50] {
            for mode in OtzariaSearchMode.allCases {
                let request = OtzariaSearchRequest(query: "אבגד", mode: mode,
                                                   distance: mode.unifiedDistance(advancedGap: gap))
                let data = try JSONEncoder().encode(request)
                let fields = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
                #expect(fields["mode"] as? String == mode.rawValue)
                let expected = mode == .advanced ? gap : (mode == .fuzzy ? 1 : 0)
                #expect(fields["distance"] as? Int == expected)
            }
        }
    }
}
