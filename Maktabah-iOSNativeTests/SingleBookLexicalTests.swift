import Testing
@testable import Maayanot

struct SingleBookLexicalTests {
    private func match(_ text: String, _ query: String, mode: SearchMode = .near, gap: Int = 1) -> Bool {
        OtzariaMaayanotBridge.matches(OtzariaMaayanotBridge.searchWords(text),
                                     terms: OtzariaMaayanotBridge.searchWords(query), mode: mode, distance: gap)
    }

    @Test func repeatedTermsNeedSeparatePositions() {
        #expect(match("אור קטן וְאוֹר", "אור אור"))
        #expect(!match("אור קטן", "אור אור"))
        #expect(!match("אור קטן קטן אור", "אור אור"))
        #expect(match("אור קטן קטן אור אור", "אור אור"))
        #expect(match("אור אור אור", "אור אור אור"))
    }

    @Test func overlappingPrefixesCannotReuseAWord() {
        #expect(!match("בבית", "בית בבית"))
        #expect(!match("בבית קטן", "בית בבית"))
        #expect(match("בבית בית", "בית בבית"))
        #expect(match("בית ובבית", "בבית בית"))
        #expect(match("בבית ובבית בית", "בית בבית בבית"))
        #expect(!match("אור בית קטן קטן בבית", "בית בבית אור"))
    }

    @Test func proximityRemainsUnorderedAndCountsTotalExtraWords() {
        #expect(match("גדול אור", "אור גדול"))
        #expect(!match("גדול אור", "אור גדול", mode: .phrase))
        #expect(!match("אור א גדול ב קטן", "אור גדול קטן"))
        #expect(match("אור א גדול ב קטן", "אור גדול קטן", gap: 2))
        #expect(match("אור גדול", "גדול אור", gap: .max))
        #expect(match("ובבית", "בית", mode: .contains))
        #expect(!match("ובבית", "בית", mode: .phrase))
        #expect(match("ובבית", "בית גדול", mode: .or))
    }
}
