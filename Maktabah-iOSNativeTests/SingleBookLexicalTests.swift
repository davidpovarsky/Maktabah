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

extension SingleBookLexicalTests {
    @Test func typographicQuotesInsideHebrewAbbreviations() {
        for quote in ["״", "\"","“","”","„","‘","’","׳","'"] {
            #expect(match("דרך רמ\(quote)א", "דרך רמ״א", mode: .phrase))
            #expect(match("רמ״א", "רמ\(quote)א", mode: .contains))
        }
        #expect(!match("רמ א", "רמ״א", mode: .phrase))
        #expect(!match("רמ־א", "רמ״א", mode: .phrase))
        #expect(match("מַיִם־אוֹר", "מים אור", mode: .phrase))
        #expect(OtzariaMaayanotBridge.searchWords("אב“גד 12,ABC") == ["אבגד", "12", "abc"])
    }
}

struct ImportedAddressTests {
    @Test func quotedDafRetainsItsSide() {
        for quote in ["״", "\"", "”", "“", "„"] {
            #expect(OtzariaMaayanotBridge.address(["דף", "י\(quote)ב:"]) == ["יב", "ב"])
            #expect(OtzariaMaayanotBridge.address(["י\(quote)ב."]) == ["יב", "א"])
            #expect(OtzariaMaayanotBridge.address(["י\(quote)ב", "ע\(quote)ב"]) == ["יב", "ב"])
        }
        #expect(OtzariaMaayanotBridge.address(["ב׳:"]) == ["ב", "ב"])
        #expect(OtzariaMaayanotBridge.address(["ב."]) == ["ב", "א"])
        #expect(OtzariaMaayanotBridge.address(["י״ב:ג"]) == ["יב", "ג"])
        #expect(OtzariaMaayanotBridge.address(["12", "ע״א"]) == ["יב", "א"])
        #expect(OtzariaMaayanotBridge.address(["פרק", "י״ב", "פסוק", "ג"]) == ["יב", "ג"])
        #expect(OtzariaMaayanotBridge.address(["י״ב"]) == ["יב"])
    }
}

extension SingleBookLexicalTests {
    @Test func longRepeatedQueriesStillCountInterveningWords() {
        let repeated = Array(repeating: "אור", count: 120)
        let separated = repeated.flatMap { [$0, "אחר"] }
        #expect(!OtzariaMaayanotBridge.matches(separated, terms: repeated, mode: .near, distance: 118))
        #expect(OtzariaMaayanotBridge.matches(separated, terms: repeated, mode: .near, distance: 119))
        #expect(OtzariaMaayanotBridge.matches(separated + repeated, terms: repeated, mode: .near, distance: 1))
        #expect(!match("אבגדאור", "אור"))
        #expect(!match("בבבבאור", "אור"))
        #expect(!match("בא", "א"))
        #expect(match("ובלאור", "אור"))
    }
}
