import Foundation
import Testing
@testable import PDFTextModel

struct SearchTextNormalizerTests {
    @Test func snippetKeepsWholeContextWordsForReadrPage17Anchor() throws {
        // Exact local neighborhood from the controlled, glyph-bearing page-17 fixture.
        let text = """
        Later on this page, needle appears again.
        Unique search anchor: readr-page-0017-alpha.
        The source PDF stays unchanged when a note is saved.
        """
        let range = (text as NSString).range(of: "readr-page-0017-alpha")
        try #require(range.location != NSNotFound)

        #expect(ReadrPDFSearchRanges.snippet(in: text, range: range)
            == "Unique search anchor: readr-page-0017-alpha. The source PDF stays unchanged")
    }

}

extension SearchTextNormalizerTests {
    @Test func nativeColumnBoundariesConstrainEveryFindModeWithoutReplacingTheNewline() {
        let text = "😀 שָׁלוֹם\nעולם\nסוף"
        let start = (text as NSString).range(of: "עולם").location
        let sectionBreaks = [start]
        for normalized in [false, true] {
            #expect(ReadrPDFSearchRanges.ranges(of: "שָׁלוֹם\nעולם", in: text,
                normalized: normalized, sectionBreaks: sectionBreaks).isEmpty)
            let ranges = ReadrPDFSearchRanges.ranges(of: "עולם\nסוף", in: text,
                normalized: normalized, sectionBreaks: sectionBreaks)
            #expect(ranges == [(text as NSString).range(of: "עולם\nסוף")])
        }
        #expect(ReadrPDFSearchRanges.snippet(in: text, range: (text as NSString).range(of: "שָׁלוֹם"),
            sectionBreaks: sectionBreaks) == "😀 שָׁלוֹם")
        #expect(ReadrPDFSearchRanges.snippet(in: text, range: (text as NSString).range(of: "עולם"),
            sectionBreaks: sectionBreaks) == "עולם סוף")
        #expect(ReadrPDFSearchRanges.ranges(of: "שלום", in: "שָׁ לֹום", normalized: true,
            recoverHebrewSpacing: true, sectionBreaks: [4]).isEmpty)
    }

    @Test func sectionStartCannotBeHiddenByAnOverlappingRejectedMatch() {
        let matches = ReadrPDFSearchRanges.ranges(of: "אבאב", in: "אבאבאב",
            normalized: false, sectionBreaks: [2])
        #expect(matches == [NSRange(location: 2, length: 4)])
    }
}

extension SearchTextNormalizerTests {
    @Test func nativeFindIncludesPrefixedHebrewAndNormalizedFindRetainsMarks() {
        let text = "היוצא והיוצא שהיוצא הַיּוֹצֵא 😀 היוצא"
        let source = text as NSString
        let literal = ReadrPDFSearchRanges.ranges(of: "היוצא", in: text, normalized: false)
        let normalized = ReadrPDFSearchRanges.ranges(of: "היוצא", in: text, normalized: true)
        #expect(literal.map { source.substring(with: $0) } == Array(repeating: "היוצא", count: 4))
        #expect(normalized.map { source.substring(with: $0) } == ["היוצא", "היוצא", "היוצא", "הַיּוֹצֵא", "היוצא"])
        #expect(Set(normalized.map(\.location)).count == 5)
    }

    @Test func HebrewSpacingRecoveryIsOptInAndRetainsActualPDFCharacters() {
        let text = "הַ יּוֹצֵא והיוצא שהיוצא היוצא והיוצא"
        let strict = ReadrPDFSearchRanges.ranges(of: "היוצא", in: text, normalized: true)
        let flexible = ReadrPDFSearchRanges.ranges(of: "היוצא", in: text, normalized: true,
                                                   recoverHebrewSpacing: true)
        #expect(strict.count == 4)
        #expect(flexible.count == 5)
        #expect(Set(strict).isSubset(of: Set(flexible)))
        #expect((text as NSString).substring(with: flexible[0]) == "הַ יּוֹצֵא")
    }

    @Test(arguments: ["ה יוצא", "הַ  יּוֹצֵא", "הַ\nיּוֹצֵא", "הַ\tיּוֹצֵא"])
    func HebrewSpacingRecoveryDoesNotJoinUnmarkedOrMultilineBoundaries(text: String) {
        #expect(ReadrPDFSearchRanges.ranges(of: "היוצא", in: text, normalized: true,
                                             recoverHebrewSpacing: true).isEmpty)
    }

    @Test func nativeFindDoesNotCapOccurrencesAndSnippetsPreserveGraphemes() {
        let text = "😀 " + Array(repeating: "needle", count: 241).joined(separator: " ")
        let matches = ReadrPDFSearchRanges.ranges(of: "needle", in: text, normalized: false)
        #expect(matches.count == 241)
        #expect(matches.first?.location == 3)
        #expect(matches.last.map { (text as NSString).substring(with: $0) } == "needle")
        #expect(ReadrPDFSearchRanges.ranges(of: "", in: text, normalized: true).isEmpty)
        #expect(ReadrPDFSearchRanges.snippet(in: "😀 needle\nsecond line", range: NSRange(location: 3, length: 6)).contains("needle second line"))
    }
    @Test func snippetKeepsPointedHebrewLiteralMarkupAndExactUTF16Range() throws {
        let text = "A deliberately overlong introduction 😀 <b>וְהַיּוֹצֵא</b> ש״ס סוף."
        let ranges = ReadrPDFSearchRanges.ranges(of: "היוצא", in: text, normalized: true)
        #expect(ranges.count == 1)
        let range = try #require(ranges.first)

        // This independently counted offset includes the emoji's two UTF-16 code units.
        #expect(range == NSRange(location: 45, length: 9))
        #expect((text as NSString).substring(with: range).utf16.elementsEqual("הַיּוֹצֵא".utf16))
        #expect(ReadrPDFSearchRanges.snippet(in: text, range: range).utf16.elementsEqual(
            "introduction 😀 <b>וְהַיּוֹצֵא</b> ש״ס סוף.".utf16))
    }

}
