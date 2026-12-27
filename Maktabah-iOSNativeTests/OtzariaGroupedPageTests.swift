import Testing
@testable import Maayanot

struct OtzariaGroupedPageTests {
    @Test func pagesCountRepresentativesWhenGrouped() {
        let hit = OtzariaEngineSearchResult(title: "Fixture", reference: "", text: "", id: 1, segment: 0,
                                            isPdf: false, filePath: "", mergedCount: 4, merged: [])
        let grouped = OtzariaSearchPage(totalCount: 12, groupCount: 3, truncated: false, results: [hit])
        #expect(grouped.hasNextPage(consumed: 2))
        #expect(!grouped.hasNextPage(consumed: 3))
        #expect(!grouped.hasNextPage(consumed: 4))
        #expect(grouped.totalCount == 12)
        let flat = OtzariaSearchPage(totalCount: 12, groupCount: nil, truncated: false, results: [hit])
        #expect(flat.hasNextPage(consumed: 3))
        #expect(!flat.hasNextPage(consumed: 12))
        let inconsistent = OtzariaSearchPage(totalCount: 5, groupCount: 7, truncated: false, results: [hit])
        #expect(!inconsistent.hasNextPage(consumed: 5))
        let zero = OtzariaSearchPage(totalCount: 5, groupCount: 0, truncated: false, results: [hit])
        #expect(zero.hasNextPage(consumed: 1))
        let partial = OtzariaSearchPage(totalCount: 12, groupCount: 3, truncated: true, results: [hit])
        #expect(partial.hasNextPage(consumed: 3))
        let empty = OtzariaSearchPage(totalCount: 12, groupCount: 3, truncated: true, results: [])
        #expect(!empty.hasNextPage(consumed: 2))
    }
}
