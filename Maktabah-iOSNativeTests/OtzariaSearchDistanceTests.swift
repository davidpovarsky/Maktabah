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

    @Test func anyOrderRoundTripsAndLegacyRequestsStayOrdered() throws {
        let encoder = JSONEncoder()
        let decoder = JSONDecoder()
        let original = try encoder.encode(OtzariaSearchRequest(query: "אור גדול"))
        var fields = try #require(JSONSerialization.jsonObject(with: original) as? [String: Any])
        #expect((fields["anyOrder"] as? Bool ?? false) == false)
        for enabled in [true, false, nil] as [Bool?] {
            fields["anyOrder"] = enabled
            let data = try JSONSerialization.data(withJSONObject: fields)
            let request = try decoder.decode(OtzariaSearchRequest.self, from: data)
            #expect(request.anyOrder == (enabled ?? false))
            let result = try #require(JSONSerialization.jsonObject(with: encoder.encode(request)) as? [String: Any])
            #expect((result["anyOrder"] as? Bool ?? false) == (enabled ?? false))
        }
    }

    @Test func onlyUniformAdvancedPhrasesRequestUnorderedHighlights() {
        var request = OtzariaSearchRequest(query: "בית אור", anyOrder: true)
        #expect(request.usesAnyOrder)
        for mode in OtzariaSearchMode.allCases {
            for scope in OtzariaSearchScope.allCases {
                for words in OtzariaWordMatchMode.allCases {
                    request.mode = mode
                    request.scope = scope
                    request.wordMatchMode = words
                    #expect(request.usesAnyOrder == (mode == .advanced && scope == .wordDistance && words == .all))
                }
            }
        }
        request = OtzariaSearchRequest(query: "בית אור", anyOrder: true, customSpacing: ["0-1": "0"])
        #expect(!request.usesAnyOrder)
    }
}
